import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var pendingSettingsTab: SettingsTab?
    private var launchFinished = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 菜单栏应用：不显示 Dock 图标，不开主窗口。
        NSApp.setActivationPolicy(.accessory)

        // 每个功能模块独立启停；remote 启动自己的 HTTP 服务，capture 只注册本机菜单。
        ModuleRegistry.shared.register(RemoteControlModule())
        ModuleRegistry.shared.register(CaptureModule.shared)
        ModuleRegistry.shared.register(SketchModule.shared)
        ModuleRegistry.shared.register(CalendarModule.shared)
        ModuleRegistry.shared.register(PetModule.shared)
        ModuleRegistry.shared.register(SystemToolModule.shared)
        ModuleRegistry.shared.register(K380Module.shared)
        ModuleRegistry.shared.register(ClashShareModule.shared)
        GlobalHotKeys.shared.install()
        MenuBarController.shared.install()
        // 自动升级最后启动：菜单栏先就绪，Sparkle 的后台检查弹窗才不会压在空状态上。
        UpdateController.shared.start()

        launchFinished = true
        if let tab = pendingSettingsTab {
            pendingSettingsTab = nil
            MenuBarController.shared.openSettings(tab: tab)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let tab = SettingsDeepLink.tab(from: url) else { continue }
            if launchFinished {
                MenuBarController.shared.openSettings(tab: tab)
                // 深链带 ?open=1 时直接弹分享窗口，便于脚本/快捷指令一键出码。
                let wantsShare = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.contains { $0.name == "open" && $0.value == "1" } == true
                if tab == .clashShare, wantsShare {
                    ClashShareModule.shared.openShareWindow()
                }
            } else {
                pendingSettingsTab = tab
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 退出时只停服务，不改用户保存的模块开关。
        DeckState.shared.stop()
    }
}

enum SettingsDeepLink {
    static let scheme = "macappcontroldeck"

    static func tab(from url: URL) -> SettingsTab? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if let queryTab = components?.queryItems?.first(where: { $0.name == "tab" })?.value,
           let tab = map(queryTab) {
            return tab
        }
        var segments: [String] = []
        if let host = url.host, !host.isEmpty { segments.append(host) }
        segments.append(contentsOf: url.path.split(separator: "/").map(String.init))
        for segment in segments {
            if let tab = map(segment) { return tab }
        }
        return nil
    }

    private static func map(_ raw: String) -> SettingsTab? {
        switch raw.lowercased() {
        case "general": return .general
        case "menu": return .menu
        case "hotkeys", "hotkey", "shortcut", "shortcuts", "keys": return .hotkeys
        case "modules": return .modules
        case "capture": return .capture
        case "sketch": return .sketch
        case "calendar": return .calendar
        case "pet": return .pet
        case "systemtool", "puremac", "cleaner": return .systemTool
        case "buttons": return .buttons
        case "devices": return .devices
        case "remote", "service": return .remoteService
        case "screen": return .screen
        case "clashshare", "clash", "clashqr": return .clashShare
        case "about": return .about
        default: return nil
        }
    }
}
