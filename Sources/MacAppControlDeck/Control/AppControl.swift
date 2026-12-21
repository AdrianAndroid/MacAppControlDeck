import AppKit
import ApplicationServices
import Foundation

struct AppActivationOutcome {
    var status: ActivateStatus
    var message: String
}

protocol AppControlling {
    func activate(bundleID: String) async -> AppActivationOutcome
}

/// 并发激活时的「只保留最新一次」闸门：新请求把旧请求标记为过期，旧流水线在下一步检查后提前退出，
/// 避免早先的点击在几秒后把前台又抢回去（表现为「最新点的那个没反应」）。
final class ActivationGate {
    private let lock = NSLock()
    private var current = 0

    func begin() -> Int {
        lock.lock()
        defer { lock.unlock() }
        current += 1
        return current
    }

    func isCurrent(_ token: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return token == current
    }
}

final class AppControl: AppControlling {
    /// 全局共享：菜单栏、手机接口、桌宠快捷栏都走同一个闸门。
    static let gate = ActivationGate()
    private let logURL: URL?
    private static var axPromptShown = false
    /// 记录"卡死态"的 bundleID → 时间，2 分钟内第二次点击则温和重启该应用。
    private let stateLock = NSLock()
    private var recentStuck: [String: Date] = [:]

    /// 弹出系统辅助功能授权对话框（每次运行最多一次）。
    static func promptAccessibilityIfNeeded() {
        guard !axPromptShown else { return }
        axPromptShown = true
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    init(logDirectory: URL? = nil) {
        let base = logDirectory ?? ConfigStore.defaultDirectory().appendingPathComponent("logs")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        logURL = base.appendingPathComponent("activation.log")
    }

    func activate(bundleID: String) async -> AppActivationOutcome {
        let token = Self.gate.begin()
        guard let appURL = bestURL(forBundleID: bundleID) else {
            log("找不到应用 \(bundleID)")
            return AppActivationOutcome(status: .appNotFound,
                                        message: "应用未找到（可能已卸载或已删除）")
        }
        guard let running = Self.runningApp(bundleID) else {
            return await launch(appURL: appURL, bundleID: bundleID, token: token)
        }
        return await activate(running: running, appURL: appURL, bundleID: bundleID, token: token)
    }

    private static func supersededOutcome() -> AppActivationOutcome {
        AppActivationOutcome(status: .superseded, message: "已切到更新的按钮，本次点击忽略")
    }

    private func launch(appURL: URL, bundleID: String, token: Int) async -> AppActivationOutcome {
        log("启动 \(bundleID)")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        do {
            _ = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
            var running: NSRunningApplication?
            for _ in 0..<8 {
                if !Self.gate.isCurrent(token) { return Self.supersededOutcome() }
                running = Self.runningApp(bundleID)
                if running != nil { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            guard let running else {
                log("启动请求返回但未确认运行")
                let isSystemLauncher = bundleID.contains("launchpad")
                return AppActivationOutcome(
                    status: .unconfirmed,
                    message: isSystemLauncher
                        ? "已打开启动台（系统界面不会以常规应用形式出现，无法确认状态）"
                        : "已发送启动请求，未能确认运行（部分系统界面不显示为常规应用）")
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Self.gate.isCurrent(token) { return Self.supersededOutcome() }
            let outcome = await activate(running: running, appURL: appURL, bundleID: bundleID, token: token)
            let message = outcome.status == .activated ? "已启动并切到前台" : outcome.message
            return AppActivationOutcome(status: .launched, message: message)
        } catch {
            log("启动失败: \(error.localizedDescription)")
            return AppActivationOutcome(status: .activationFailed,
                                        message: "启动失败：\(error.localizedDescription)")
        }
    }

    private func activate(running: NSRunningApplication,
                          appURL: URL,
                          bundleID: String,
                          token: Int) async -> AppActivationOutcome {
        let policy = running.activationPolicy
        log("激活 \(bundleID) policy=\(policy.rawValue) hidden=\(running.isHidden)")

        // 策略零（首选）：通过辅助功能按下 Dock 里该应用的图标。
        // 与真人点击 Dock 完全等价——由 Dock 进程执行激活，
        // 天然支持"切换到窗口所在桌面空间"，连卡死态也能一次点开。
        if AXIsProcessTrusted() {
            let pressed = pressDockIcon(bundleID: bundleID, appURL: appURL)
            log("Dock 图标 AXPress -> \(pressed)")
            if pressed, let outcome = await evaluationIfSettled(bundleID, strategy: "Dock点击", wasHidden: running.isHidden, timeout: 2.0, token: token) {
                return outcome
            }
        }

        // 策略零点五：辅助功能已授权时，直接对目标窗口执行 AXRaise——
        // 这是唯一能可靠触发"切到窗口所在桌面空间并置于前台"的手段。
        if AXIsProcessTrusted() {
            let raised = await raiseWindow(pid: running.processIdentifier)
            log("AXRaise -> \(raised)")
            if raised, let outcome = await evaluationIfSettled(bundleID, strategy: "策略零", wasHidden: running.isHidden, timeout: 1.5, token: token) {
                return outcome
            }
        } else {
            log("辅助功能未授权，跳过 AXRaise")
        }

        // 策略零点七：目标在跑但一个窗口都没有（Chrome 常见只剩后台实例）。
        // LSOpen 对已在运行的应用等价于 `open -a`，会触发 applicationShouldHandleReopen 重新开窗。
        if running.activationPolicy == .regular, axWindowState(bundleID).total == 0 {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            if (try? await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)) != nil {
                log("目标无任何窗口，已发送 reopen")
                try? await Task.sleep(nanoseconds: 600_000_000)
                if !Self.gate.isCurrent(token) { return Self.supersededOutcome() }
                if let outcome = await evaluationIfSettled(bundleID, strategy: "reopen",
                                                           wasHidden: running.isHidden, timeout: 1.5, token: token) {
                    return outcome
                }
            } else {
                log("reopen 请求失败")
            }
        }

        // 策略一：macOS 14+ 的上下文激活
        let contextOK = await running.activate(from: NSRunningApplication.current)
        log("activate(from:) -> \(contextOK)")
        if let outcome = await evaluationIfSettled(bundleID, strategy: "策略一", wasHidden: running.isHidden,
                                                   timeout: 1.5, token: token) {
            return outcome
        }

        // 策略二：通过 LaunchServices 重新打开（与 open -a 同路径，常用于绕过聚焦保护）。
        // 注意：对 Java/JetBrains 类应用，后台进程的 LSOpen 只会标记“前台”而不切换空间。
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        if (try? await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)) != nil {
            log("openApplication(激活) 已调用")
            if let outcome = await evaluationIfSettled(bundleID, strategy: "策略二", wasHidden: false,
                                                       timeout: 1.5, token: token) {
                return outcome
            }
        } else {
            log("openApplication(激活) 失败")
        }

        // 全部策略未成功：按真实原因反馈，不谎报
        let frontID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let isTargetFront = Self.isBundle(frontID, bundleID)
        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "未知应用"
        log("未能切前台，当前前台=\(front) policy=\(policy.rawValue) 可见窗口=\(visibleWindowCount(bundleID)) 离屏窗口=\(offscreenWindowCount(bundleID))")
        if policy == .accessory || policy == .prohibited {
            return AppActivationOutcome(
                status: .unconfirmed,
                message: "已向该应用发送激活请求，但它是菜单栏/后台类应用，没有可确认的前台窗口（当前前台：\(front)）")
        }
        if !AXIsProcessTrusted() {
            Self.promptAccessibilityIfNeeded()
            return AppActivationOutcome(
                status: .unconfirmed,
                message: "系统未允许切到前台（当前前台：\(front)）。请到 系统设置 → 隐私与安全性 → 辅助功能 授权本程序并重启，之后可稳定切换")
        }
        if isTargetFront {
            let axState = axWindowState(bundleID)
            if axState.total == 0 {
                return AppActivationOutcome(
                    status: .unconfirmed,
                    message: "已切到前台，但这个应用当前没有任何窗口（可能被关掉了），请再点一次或在 Mac 上打开一个窗口")
            }
            return AppActivationOutcome(
                status: .unconfirmed,
                message: "系统只把应用标记为前台，窗口没有跟过来（多为辅助功能权限未授权）。请到 App 设置页授权后重试")
        }
        return AppActivationOutcome(
            status: .unconfirmed,
            message: "系统未允许该应用切到前台（当前前台：\(front)）。可能受聚焦保护阻拦，请再点一次或在 Mac 上确认")
    }

    /// 成功判定：仅以"目标成为最前台应用"为准，与 app-control 规格一致。
    /// 进程内 CGWindowList 存在缓存偏差，窗口数只写诊断日志，不作为成功/失败依据。
    private func evaluationIfSettled(_ bundleID: String,
                                     strategy: String,
                                     wasHidden: Bool,
                                     timeout: TimeInterval,
                                     token: Int) async -> AppActivationOutcome? {
        let front = await waitForFront(bundleID, timeout: timeout)
        if !Self.gate.isCurrent(token) {
            log("判定(\(strategy)) 已被更新的点击取代，放弃本次")
            return Self.supersededOutcome()
        }
        let axState = axWindowState(bundleID)
        log("判定(\(strategy)) 前台=\(front) AX窗口=\(axState.total) 未最小化=\(axState.unminimized) "
            + "可见窗口=\(visibleWindowCount(bundleID)) 离屏窗口=\(offscreenWindowCount(bundleID))")
        guard front else { return nil }
        /* 有辅助功能权限时，「前台但没有可显示窗口」不算完成：
           常见于同 bundleID 有多个实例（Chrome）或窗口被最小化，要继续走策略把窗口找回来。 */
        if AXIsProcessTrusted(),
           Self.runningApp(bundleID)?.activationPolicy == .regular,
           axState.unminimized == 0 {
            log("判定(\(strategy)) 目标已在前台但没有可显示窗口，继续尝试")
            return nil
        }
        return AppActivationOutcome(status: .activated,
                                    message: wasHidden ? "已取消隐藏并切到前台" : "已切换到前台")
    }

    /// 轮询等待：目标成为最前台应用。
    private func waitForFront(_ bundleID: String,
                              timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if Self.isBundle(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, bundleID) {
                return true
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        return Self.isBundle(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, bundleID)
    }

    /// 通过 CoreGraphics 统计目标应用在当前屏幕/空间上的可见窗口数量（无需辅助功能权限）。
    private func visibleWindowCount(_ bundleID: String) -> Int { windowCount(bundleID, onscreen: true) }

    /// 统计目标应用不在当前空间（或已最小化）的窗口数量，用于区分"无窗口"与"窗口在别处"。
    private func offscreenWindowCount(_ bundleID: String) -> Int { windowCount(bundleID, onscreen: false) }

    private func windowCount(_ bundleID: String, onscreen: Bool) -> Int {
        let pids = Set(Self.runningApps(bundleID).map(\.processIdentifier))
        guard !pids.isEmpty else { return 0 }
        var options: CGWindowListOption = [.excludeDesktopElements]
        if onscreen { options.insert(.optionOnScreenOnly) }
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return 0
        }
        return list.filter { info in
            let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t
            let layer = info[kCGWindowLayer as String] as? Int ?? -1
            let onScreenNow = info[kCGWindowIsOnscreen as String] as? Bool ?? false
            let bounds = info[kCGWindowBounds as String] as? [String: Any]
            let width = bounds?["Width"] as? Double ?? 0
            let height = bounds?["Height"] as? Double ?? 0
            return ownerPID.map(pids.contains) == true && layer == 0 && onScreenNow != onscreen
                && width > 1 && height > 1
        }.count
    }

    /// 通过辅助功能"按下"Dock 中该应用的图标（等价于真人点击 Dock）。
    private func pressDockIcon(bundleID: String, appURL: URL) -> Bool {
        guard let dock = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.dock" }) else {
            return false
        }
        let dockElement = AXUIElementCreateApplication(dock.processIdentifier)
        var cfChildren: CFTypeRef?
        guard AXUIElementCopyAttributeValue(dockElement, kAXChildrenAttribute as CFString, &cfChildren) == .success,
              let dockList = (cfChildren as? [AXUIElement])?.first else { return false }
        var cfItems: CFTypeRef?
        guard AXUIElementCopyAttributeValue(dockList, kAXChildrenAttribute as CFString, &cfItems) == .success,
              let items = cfItems as? [AXUIElement] else { return false }

        var names = [Self.runningApp(bundleID)?.localizedName,
                     appURL.deletingPathExtension().lastPathComponent,
                     Bundle(url: appURL)?.object(forInfoDictionaryKey: "CFBundleName") as? String].compactMap { $0 }
        names = names.map(Self.normalizeName).filter { !$0.isEmpty }
        for item in items {
            var cfTitle: CFTypeRef?
            guard AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &cfTitle) == .success,
                  let title = cfTitle as? String else { continue }
            let normalized = Self.normalizeName(title)
            // 跳过空标题项（Dock 分隔符等）：空串的 hasPrefix 恒为 true，会误匹配任意应用
            guard !normalized.isEmpty else { continue }
            // "DevEco-Studio" vs 显示名 "DevEco Studio"：归一化后互相包含即可
            guard names.contains(where: { $0 == normalized || normalized.hasPrefix($0) || $0.hasPrefix(normalized) }) else { continue }
            if AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
                log("已按下 Dock 图标: \(title)")
                return true
            }
        }
        return false
    }

    static func normalizeName(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// 用辅助功能 API 直接"提升"目标应用的窗口（会顺带取消最小化）。
    /// 对窗口在其他桌面空间的应用，AXRaise 会让系统直接切到该空间。
    private func raiseWindow(pid: pid_t) async -> Bool {
        let appElement = AXUIElementCreateApplication(pid)
        var cfWindows: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &cfWindows) == .success,
              let windows = cfWindows as? [AXUIElement] else { return false }
        for window in windows {
            var cfSize: CFTypeRef?
            guard AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &cfSize) == .success,
                  cfSize != nil else { continue }
            let sizeValue = cfSize as! AXValue
            var size = CGSize.zero
            guard AXValueGetValue(sizeValue, .cgSize, &size), size.width > 100, size.height > 100 else { continue }
            var cfMinimized: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &cfMinimized) == .success,
               (cfMinimized as? Bool) == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            if AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success {
                return true
            }
        }
        return false
    }

    static func isBundle(_ lhs: String?, _ rhs: String) -> Bool {
        guard let lhs else { return false }
        return lhs.caseInsensitiveCompare(rhs) == .orderedSame
    }

    /// 同一 bundleID 的所有未退出实例（Chrome 常见的 helper、旧实例都会命中）。
    static func runningApps(_ bundleID: String) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            isBundle($0.bundleIdentifier, bundleID) && !$0.isTerminated
        }
    }

    /// 选「真正在用的那个实例」：前台 > 有窗口 > regular 策略 > 第一个。
    /// Chrome 会同时存在 0 窗口的旧实例与 helper 进程，只取第一个会让点击落在一个没有窗口的实例上。
    static func runningApp(_ bundleID: String) -> NSRunningApplication? {
        let instances = runningApps(bundleID)
        guard !instances.isEmpty else { return nil }
        if let active = instances.first(where: { $0.isActive }) { return active }
        if let windowed = instances.first(where: { axWindowCount(pid: $0.processIdentifier) > 0 }) { return windowed }
        if let regular = instances.first(where: { $0.activationPolicy == .regular }) { return regular }
        return instances.first
    }

    private static func axWindowCount(pid: pid_t) -> Int {
        let element = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return 0 }
        return windows.count
    }

    /// 目标应用所有实例的窗口统计：总数与未最小化数。
    private func axWindowState(_ bundleID: String) -> (total: Int, unminimized: Int) {
        var total = 0
        var unminimized = 0
        for app in Self.runningApps(bundleID) {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement] else { continue }
            total += windows.count
            for window in windows {
                var cfMinimized: CFTypeRef?
                let minimized = AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &cfMinimized) == .success
                    && (cfMinimized as? Bool) == true
                if !minimized { unminimized += 1 }
            }
        }
        return (total, unminimized)
    }

    private func bestURL(forBundleID bundleID: String) -> URL? {
        let urls = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)
        if urls.isEmpty { return nil }
        return urls.min { priority($0) < priority($1) }
    }

    private func priority(_ url: URL) -> Int {
        let path = url.path
        if path.hasPrefix("/Applications/") { return 0 }
        if path.hasPrefix("/Applications/Utilities/") { return 1 }
        if path.hasPrefix("/System/Applications/") { return 2 }
        if path.hasPrefix(NSHomeDirectory()) { return 3 }
        return 4
    }

    private func log(_ line: String) {
        guard let logURL else { return }
        let text = "[\(Date().formatted(date: .numeric, time: .standard))] \(line)\n"
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(Data(text.utf8))
            try? handle.close()
        } else {
            try? Data(text.utf8).write(to: logURL)
        }
    }
}

enum AppEnumerator {
    static func installedApps() -> [InstalledApp] {
        var roots: [URL] = []
        let home = FileManager.default.homeDirectoryForCurrentUser
        roots += [URL(fileURLWithPath: "/Applications"),
                  URL(fileURLWithPath: "/System/Applications"),
                  home.appendingPathComponent("Applications")]
        var seen = Set<String>()
        var result: [InstalledApp] = []
        let fm = FileManager.default
        for root in roots {
            guard fm.fileExists(atPath: root.path) else { continue }
            let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: nil,
                                           options: [.skipsPackageDescendants])
            while let file = enumerator?.nextObject() as? URL {
                guard file.pathExtension == "app" else { continue }
                enumerator?.skipDescendants()
                guard let bundle = Bundle(url: file),
                      let bundleID = bundle.bundleIdentifier else { continue }
                guard !seen.contains(bundleID) else { continue }
                seen.insert(bundleID)
                let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? file.deletingPathExtension().lastPathComponent
                result.append(InstalledApp(name: name, bundleID: bundleID, path: file.path))
            }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

enum IconCache {
    static func cachedIconURL(appPath: String, cacheURL: URL) -> URL? {
        if FileManager.default.fileExists(atPath: cacheURL.path) { return cacheURL }
        guard let png = pngData(appPath: appPath) else { return nil }
        try? png.write(to: cacheURL)
        return cacheURL
    }

    static func pngData(appPath: String) -> Data? {
        let nsImage = NSWorkspace.shared.icon(forFile: appPath)
        guard nsImage.size.width > 0 else { return nil }
        let size = NSSize(width: 128, height: 128)
        let target = NSImage(size: size)
        target.lockFocus()
        nsImage.draw(in: NSRect(origin: .zero, size: size),
                     from: NSRect(origin: .zero, size: nsImage.size),
                     operation: .copy, fraction: 1.0)
        target.unlockFocus()
        guard let tiff = target.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
