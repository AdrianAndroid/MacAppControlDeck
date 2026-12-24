import AppKit
import SwiftUI

/// 原生状态栏菜单：macshot 同款形态——菜单栏常驻、下拉里是功能按钮、
/// 设置收进独立的首选项窗口。用 NSMenu 而不是 SwiftUI MenuBarExtra，
/// 因为只有原生菜单能给菜单项渲染真实应用图标。
final class MenuBarController: NSObject, NSMenuDelegate {
    static let shared = MenuBarController()

    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private var menuKeyObserver: CFRunLoopObserver?
    private var menuLocalKeyMonitor: Any?
    private var settingsWindow: NSWindow?
    private let state = DeckState.shared

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let button = item.button
        if let button {
            button.image = NSImage(systemSymbolName: "slider.horizontal.3",
                                   accessibilityDescription: "Mac 应用快捷控制台")
            button.image?.isTemplate = true
            button.toolTip = "Mac 应用快捷控制台"
        }
        // 位置由系统记住：按住 ⌘ 拖动一次即可固定顺序。
        item.autosaveName = "MacAppControlDeck.main"
        menu.delegate = self
        rebuild()
        item.menu = menu
        statusItem = item
        installMainMenu()
    }

    /// 菜单栏应用改用 AppKit 主入口后，系统不再提供默认应用菜单。
    /// 这里保留最常用的三项，保证设置窗口聚焦时 ⌘, 与 ⌘Q 仍可用。
    private func installMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 Mac 应用快捷控制台",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "设置…",
                                      action: #selector(openSettingsFromMenu),
                                      keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        /* ⌘Q 只收起窗口：这是个常驻状态栏的服务，误按退出等于停掉手机面板与桌宠。 */
        let closeItem = NSMenuItem(title: "关闭窗口",
                                   action: #selector(closeFrontWindow),
                                   keyEquivalent: "q")
        closeItem.target = self
        appMenu.addItem(closeItem)
        let quitItem = NSMenuItem(title: "退出 Mac 应用快捷控制台",
                                  action: #selector(quit),
                                  keyEquivalent: "")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu

        NSApp.mainMenu = mainMenu
    }

    // MARK: - 菜单构建

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild()
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu, GlobalHotKeys.shared.beginMenuCaptureKeys() else { return }
        menuLocalKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let fullScreen = GlobalHotKeys.shared.menuCaptureIsFullScreen(for: event) else {
                return event
            }
            self.captureTrackedMenu(fullScreen: fullScreen)
            return nil
        }
        // AppKit 的普通本地监视器看不到菜单跟踪循环直接取走的事件。
        menuKeyObserver = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeSources.rawValue,
                                                             true, 0) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.checkTrackedMenuEvents() }
        }
        if let menuKeyObserver {
            let mode = CFRunLoopMode(RunLoop.Mode.eventTracking.rawValue as CFString)
            CFRunLoopAddObserver(CFRunLoopGetMain(), menuKeyObserver, mode)
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        if let menuKeyObserver { CFRunLoopObserverInvalidate(menuKeyObserver) }
        menuKeyObserver = nil
        if let menuLocalKeyMonitor { NSEvent.removeMonitor(menuLocalKeyMonitor) }
        menuLocalKeyMonitor = nil
        GlobalHotKeys.shared.endMenuCaptureKeys()
    }

    @MainActor
    private func checkTrackedMenuEvents() {
        var events: [NSEvent] = []
        while let event = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: .eventTracking, dequeue: true) {
            events.append(event)
        }
        var capture: Bool?
        for event in events {
            if capture == nil, let fullScreen = GlobalHotKeys.shared.menuCaptureIsFullScreen(for: event) {
                capture = fullScreen
            } else {
                NSApp.postEvent(event, atStart: false)
            }
        }
        if let capture { captureTrackedMenu(fullScreen: capture) }
    }

    @MainActor
    private func captureTrackedMenu(fullScreen: Bool) {
        CaptureModule.shared.captureOpenMenu(fullScreen: fullScreen) { [menu] in
            menu.cancelTrackingWithoutAnimation()
        }
    }

    private func rebuild() {
        menu.removeAllItems()

        // 一级菜单 = 「常用」+ 每个已启用模块一个子菜单。
        // 模块内的命令顺序、隐藏、置顶都由 MenuCustomization 决定。
        let customization = MenuCustomization.shared
        let modules = customization.orderedModules(ModuleRegistry.shared.modules)
        var pinned: [NSMenuItem] = []

        for module in modules {
            for raw in module.menuItems() {
                if let submenu = raw.submenu {
                    let rebuilt = customized(submenu, moduleID: module.id, pinned: &pinned)
                    raw.submenu = rebuilt
                    collectPinned(in: rebuilt, into: &pinned)
                }
                menu.addItem(raw)
            }
        }

        // 置顶命令直接平铺在一级菜单顶部，顺序以设置页保存的置顶顺序为准。
        let pinOrder = customization.pinnedIDs()
        pinned.sort { lhs, rhs in
            let left = pinOrder.firstIndex(of: lhs.identifier?.rawValue ?? "") ?? Int.max
            let right = pinOrder.firstIndex(of: rhs.identifier?.rawValue ?? "") ?? Int.max
            return left < right
        }
        if !pinned.isEmpty {
            for (index, item) in pinned.enumerated() {
                menu.insertItem(clone(item), at: index)
            }
            menu.insertItem(.separator(), at: pinned.count)
        }

        menu.addItem(.separator())
        menu.addItem(actionItem("检查更新…", #selector(checkForUpdatesFromMenu),
                                image: "arrow.triangle.2.circlepath"))
        menu.addItem(actionItem("设置…", #selector(openSettingsFromMenu),
                                image: "gearshape", keyEquivalent: ","))
        menu.addItem(.separator())
        /* 退出不带键盘快捷键：常驻服务，退出必须显式点这一项。 */
        menu.addItem(actionItem("退出 Mac 应用快捷控制台", #selector(quit), image: "power"))
    }

    /// 原地重排模块子菜单：按保存顺序排列、去掉隐藏项，并收集置顶命令。
    /// 不能把旧菜单里的 item 直接加进一个新菜单，AppKit 会抛异常中断装配。
    private func customized(_ submenu: NSMenu, moduleID: String, pinned: inout [NSMenuItem]) -> NSMenu {
        let customization = MenuCustomization.shared
        var commands: [(id: String, item: NSMenuItem)] = []
        var seen = Set<String>()
        for item in submenu.items {
            guard !item.isSeparatorItem else { continue }
            var identifier = item.identifier?.rawValue ?? ""
            if identifier.isEmpty {
                identifier = "\(moduleID).\(MenuCustomization.slug(item.title))"
            }
            var unique = identifier
            var suffix = 2
            while seen.contains(unique) {
                unique = "\(identifier)#\(suffix)"
                suffix += 1
            }
            seen.insert(unique)
            item.identifier = NSUserInterfaceItemIdentifier(unique)
            commands.append((unique, item))
        }
        guard !commands.isEmpty else { return submenu }

        let ids = commands.map(\.id)
        let ordered = customization.orderedCommandIDs(ids, moduleID: moduleID)
        let hidden = customization.hiddenCommands(moduleID)
        var byID: [String: NSMenuItem] = [:]
        for command in commands { byID[command.id] = command.item }

        submenu.removeAllItems()
        for id in ordered {
            guard let item = byID[id] else { continue }
            if customization.isPinned(id) { pinned.append(item) }
            if hidden.contains(id) { continue }
            submenu.addItem(item)
        }
        if submenu.items.isEmpty {
            let empty = NSMenuItem(title: "模块内命令已全部隐藏", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        }
        return submenu
    }

    /// 「应用」「快捷操作」等二级子菜单里的命令也要能置顶，递归把命中项收集出来。
    private func collectPinned(in menu: NSMenu, into pinned: inout [NSMenuItem]) {
        let customization = MenuCustomization.shared
        var known = Set(pinned.compactMap { $0.identifier?.rawValue })
        for item in menu.items {
            if let id = item.identifier?.rawValue,
               customization.isPinned(id),
               !known.contains(id) {
                pinned.append(item)
                known.insert(id)
            }
            if let submenu = item.submenu {
                collectPinned(in: submenu, into: &pinned)
            }
        }
    }

    private func clone(_ item: NSMenuItem) -> NSMenuItem {
        let copy = NSMenuItem(title: item.title, action: item.action, keyEquivalent: item.keyEquivalent)
        copy.target = item.target
        copy.representedObject = item.representedObject
        copy.image = item.image
        copy.state = item.state
        copy.isEnabled = item.isEnabled
        copy.identifier = item.identifier
        if let sub = item.submenu {
            let menu = NSMenu(title: sub.title)
            sub.items.forEach { menu.addItem(clone($0)) }
            copy.submenu = menu
        }
        return copy
    }


    private func actionItem(_ title: String,
                            _ selector: Selector,
                            image: String? = nil,
                            keyEquivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: keyEquivalent)
        item.target = self
        if let image {
            item.image = NSImage(systemSymbolName: image, accessibilityDescription: nil)
        }
        return item
    }

    // MARK: - 动作

    @objc private func checkForUpdatesFromMenu() {
        UpdateController.shared.checkForUpdates()
    }

    @objc private func openSettingsFromMenu() {
        openSettings()
    }

    /// ⌘Q：只关闭当前活动窗口，进程继续常驻状态栏并对外服务。
    @objc private func closeFrontWindow() {
        let target = NSApp.keyWindow ?? settingsWindow
        guard let target, target.isVisible else { return }
        target.performClose(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - 首选项窗口

    func openSettings(tab: SettingsTab? = nil) {
        if let tab {
            state.requestedSettingsTab = tab
        }
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: hosting)
            window.title = "设置"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
