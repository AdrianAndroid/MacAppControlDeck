import AppKit
import Foundation

/// 桌宠快捷栏的图标来源。
enum PetDockSource: String, CaseIterable, Identifiable {
    case deckApps
    case runningApps

    var id: String { rawValue }

    var label: String {
        switch self {
        case .deckApps: return "手机 Deck 应用"
        case .runningApps: return "当前运行的应用"
        }
    }

}

/// 运行中应用的纯数据快照，过滤与排序都在此之上进行，便于单元测试。
struct PetDockRunningApp: Equatable {
    var bundleID: String
    var name: String
    var path: String
    var launchDate: Date?
    var pid: Int32
    var isRegular: Bool
    var isTerminated: Bool

    init(application: NSRunningApplication) {
        bundleID = application.bundleIdentifier ?? ""
        name = application.localizedName ?? application.bundleIdentifier ?? ""
        path = application.bundleURL?.path ?? ""
        launchDate = application.launchDate
        pid = application.processIdentifier
        isRegular = application.activationPolicy == .regular
        isTerminated = application.isTerminated
    }

    init(bundleID: String,
         name: String,
         path: String = "",
         launchDate: Date?,
         pid: Int32,
         isRegular: Bool = true,
         isTerminated: Bool = false) {
        self.bundleID = bundleID
        self.name = name
        self.path = path
        self.launchDate = launchDate
        self.pid = pid
        self.isRegular = isRegular
        self.isTerminated = isTerminated
    }
}

/// 快捷栏上的一次点击会落在哪一格。
enum PetDockHitTarget: Equatable {
    /// 运行来源下最前面的刷新格。
    case refresh
    case app(Int)
}

/// 快捷栏排版与命中：运行来源在最前面多一格刷新按钮，其余仍是应用图标。
enum PetDockLayout {
    /// 运行来源是否显示刷新格。
    static func hasRefresh(source: PetDockSource) -> Bool {
        source == .runningApps
    }

    /// 胶囊里一共几格（含刷新格）。
    static func tileCount(appCount: Int, hasRefresh: Bool) -> Int {
        max(0, appCount) + (hasRefresh ? 1 : 0)
    }

    /// 按内容坐标（已扣除滚动偏移）判定落在哪一格；落在间距或界外返回 nil。
    static func target(contentX: CGFloat,
                       padding: CGFloat,
                       tile: CGFloat,
                       spacing: CGFloat,
                       appCount: Int,
                       hasRefresh: Bool) -> PetDockHitTarget? {
        let step = tile + spacing
        guard step > 0 else { return nil }
        let raw = (contentX - padding) / step
        guard raw >= 0 else { return nil }
        let index = Int(floor(raw))
        let within = contentX - (padding + CGFloat(index) * step)
        guard within >= 0, within <= tile else { return nil }

        if hasRefresh {
            if index == 0 { return .refresh }
            let appIndex = index - 1
            return appIndex < appCount ? .app(appIndex) : nil
        }
        return index < appCount ? .app(index) : nil
    }

    /// 换行模式的二维命中：先按行列还原格子，再映射到刷新格或应用。
    static func wrappedTarget(content: CGPoint,
                              paddingX: CGFloat,
                              paddingY: CGFloat,
                              tile: CGFloat,
                              spacing: CGFloat,
                              appCount: Int,
                              hasRefresh: Bool,
                              columns: Int) -> PetDockHitTarget? {
        let step = tile + spacing
        guard step > 0, columns > 0 else { return nil }
        let col = Int(floor((content.x - paddingX) / step))
        let row = Int(floor((content.y - paddingY) / step))
        guard col >= 0, col < columns, row >= 0 else { return nil }
        let withinX = content.x - (paddingX + CGFloat(col) * step)
        let withinY = content.y - (paddingY + CGFloat(row) * step)
        guard withinX >= 0, withinX <= tile, withinY >= 0, withinY <= tile else { return nil }

        let index = row * columns + col
        let total = tileCount(appCount: appCount, hasRefresh: hasRefresh)
        guard index < total else { return nil }
        if hasRefresh {
            return index == 0 ? .refresh : .app(index - 1)
        }
        return .app(index)
    }
}

/// 快捷栏列表来源：Deck 配置的应用，或当前运行中的应用。
///
/// 运行中的应用被合成为临时 `ButtonConfig`（不落盘、不进手机面板），
/// 因此排序、点击、悬停与拖动全部复用现有链路。
@MainActor
enum PetDockFeed {
    /// 本程序自身不进入运行列表。
    static var ownBundleID: String {
        Bundle.main.bundleIdentifier ?? "com.zhaojian.MacAppControlDeck"
    }

    static func apps(for source: PetDockSource, configured: [ButtonConfig]) -> [ButtonConfig] {
        apps(for: source, configured: configured, running: NSWorkspace.shared.runningApplications)
    }

    /// 复用同一次 `runningApplications` 快照，避免 3 秒轮询里枚举两遍进程。
    static func apps(for source: PetDockSource,
                     configured: [ButtonConfig],
                     running: [NSRunningApplication]) -> [ButtonConfig] {
        switch source {
        case .deckApps:
            return configured
        case .runningApps:
            return assemble(running: running.map(PetDockRunningApp.init(application:)), configured: configured)
        }
    }

    static func snapshot(from applications: [NSRunningApplication] = NSWorkspace.shared.runningApplications) -> [PetDockRunningApp] {
        applications.map(PetDockRunningApp.init(application:))
    }

    /// 过滤、去重并合成按钮项：
    /// Deck 已配置且正在运行的应用按配置顺序在前，其余按启动时间正序追加。
    static func assemble(running: [PetDockRunningApp],
                         configured: [ButtonConfig],
                         excluding: Set<String>? = nil) -> [ButtonConfig] {
        let excluded = excluding ?? [ownBundleID]
        var seen = Set<String>()
        let candidates = running
            .filter { $0.isRegular && !$0.isTerminated }
            .filter { !$0.bundleID.isEmpty && !excluded.contains($0.bundleID) }
            .sorted { lhs, rhs in
                let l = lhs.launchDate ?? .distantFuture
                let r = rhs.launchDate ?? .distantFuture
                if l == r { return lhs.pid < rhs.pid }
                return l < r
            }
            .filter { seen.insert($0.bundleID).inserted }

        let byBundleID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.bundleID, $0) })
        var ordered: [PetDockRunningApp] = []
        var used = Set<String>()
        for button in configured {
            guard let item = byBundleID[button.bundleID], !used.contains(item.bundleID) else { continue }
            ordered.append(item)
            used.insert(item.bundleID)
        }
        ordered.append(contentsOf: candidates.filter { !used.contains($0.bundleID) })

        return ordered.enumerated().map { index, item in
            ButtonConfig(id: "running.\(item.bundleID)",
                         kind: .app,
                         name: item.name.isEmpty ? item.bundleID : item.name,
                         bundleID: item.bundleID,
                         appPath: item.path,
                         sortOrder: index)
        }
    }
}

/// 快捷栏右键菜单的执行器：按 bundleID 找到运行中的进程再退出。
/// 抽出来是为了让「空 bundleID / 已退出进程」这类边界可测。
@MainActor
enum PetDockTerminator {
    @discardableResult
    static func quit(bundleID: String,
                     force: Bool,
                     apps: [NSRunningApplication] = NSWorkspace.shared.runningApplications) -> Bool {
        guard !bundleID.isEmpty,
              let app = apps.first(where: { !$0.isTerminated && $0.bundleIdentifier == bundleID })
        else { return false }
        return force ? app.forceTerminate() : app.terminate()
    }
}

/// 快捷栏图标缓存：NSWorkspace.icon(forFile:) 每次渲染都查 LaunchServices，
/// 悬停重绘时开销明显；按 appPath / 符号缓存 NSImage，路径变了自然换键。
@MainActor
enum PetDockIconCache {
    private static var images: [String: NSImage] = [:]

    static func icon(for button: ButtonConfig, from deck: DeckState) -> NSImage {
        let key: String
        if button.kind == .app, !button.appPath.isEmpty {
            key = "app:" + button.appPath
        } else {
            key = "\(button.kind.rawValue):\(button.builtinAction ?? button.shortcut?.symbol ?? button.id)"
        }
        if let hit = images[key] { return hit }
        let image = deck.icon(for: button)
        images[key] = image
        return image
    }

    static func clear() {
        images.removeAll()
    }
}

/// 快捷栏落点：贴在桌宠下方；下方放不下时翻到桌宠上方，并夹在屏幕可见区内。
/// 屏幕边缘留 4pt 内缩，避免窗口贴边后最外一格点不到。
enum PetDockPlacement {
    static let margin: CGFloat = 4

    static func origin(petFrame: NSRect,
                       dockSize: NSSize,
                       visibleFrame: NSRect,
                       margin: CGFloat = PetDockPlacement.margin) -> NSPoint {
        let minX = visibleFrame.minX + margin
        let maxX = visibleFrame.maxX - dockSize.width - margin
        var x = petFrame.midX - dockSize.width / 2
        x = maxX < minX ? visibleFrame.midX - dockSize.width / 2 : min(maxX, max(minX, x))

        let minY = visibleFrame.minY + margin
        let maxY = visibleFrame.maxY - dockSize.height - margin
        var y = petFrame.minY - dockSize.height
        if y < minY { y = petFrame.maxY }
        y = maxY < minY ? minY : min(maxY, max(minY, y))
        return NSPoint(x: x, y: y)
    }
}

extension PetDockPlacement {
    /// 仅快捷栏模式：把窗口原点夹在可见区内并留 margin。
    static func clampOrigin(_ origin: NSPoint,
                            dockSize: NSSize,
                            visibleFrame: NSRect,
                            margin: CGFloat = PetDockPlacement.margin) -> NSPoint {
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - dockSize.width - margin)
        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - dockSize.height - margin)
        return NSPoint(x: min(maxX, max(minX, origin.x)),
                       y: min(maxY, max(minY, origin.y)))
    }

    /// 仅快捷栏模式默认位置：底部居中、离底 56pt（避开 macOS Dock）。
    static func defaultDockOnlyOrigin(dockSize: NSSize, visibleFrame: NSRect) -> NSPoint {
        let x = visibleFrame.midX - dockSize.width / 2
        let y = min(visibleFrame.minY + 56,
                    max(visibleFrame.minY + margin, visibleFrame.maxY - dockSize.height - margin))
        return NSPoint(x: x, y: y)
    }
}
