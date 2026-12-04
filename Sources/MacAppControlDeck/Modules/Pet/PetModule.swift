import AppKit
import Combine
import SwiftUI

/// 菜单栏长期持有的轻量代理。隐藏桌宠后释放整条 runtime。
@MainActor
final class PetModule: FeatureModule {
    static let id = "pet"
    static let shared = PetModule()
    static let runtimeDidChange = Notification.Name("PetModule.runtimeDidChange")

    private var runtime: PetRuntime?
    private var modeCancellable: AnyCancellable?

    private init() {
        /* 设置里切换「仅快捷栏」立即生效。 */
        modeCancellable = PetSettings.shared.$dockOnly
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                self?.applyDockOnly(enabled)
            }
    }

    var id: String { Self.id }
    var title: String { "桌面宠物" }
    var summary: String { "BongoCat 和 KeyCat 键鼠互动桌宠，透明置顶，隐藏即释放。" }
    var systemImage: String { "cat.fill" }
    var defaultEnabled: Bool { true }

    var isRuntimeLoaded: Bool { runtime != nil }

    func start() {
        let settings = PetSettings.shared
        if settings.dockOnly {
            settings.firstRunDone = true
            PetDockCenter.shared.enterDockOnly(width: dockWidthForCurrentSetting())
            return
        }
        if settings.visible || !settings.firstRunDone {
            let runtime = ensureRuntime()
            runtime.start()
            if !settings.firstRunDone {
                settings.firstRunDone = true
                runtime.show()
            } else if settings.visible {
                runtime.show()
            }
        }
    }

    func stop() {
        releaseRuntime()
    }

    func open() {
        if PetSettings.shared.dockOnly {
            PetDockCenter.shared.enterDockOnly(width: dockWidthForCurrentSetting())
            return
        }
        let runtime = ensureRuntime()
        runtime.start()
        runtime.show()
    }

    func toggle() {
        if PetSettings.shared.dockOnly {
            if PetDockCenter.shared.isDockOnlyVisible {
                hide()
            } else {
                PetDockCenter.shared.enterDockOnly(width: dockWidthForCurrentSetting())
            }
            return
        }
        if let runtime, runtime.isOpen {
            runtime.hide()
        } else {
            open()
        }
    }

    func hide() {
        if PetSettings.shared.dockOnly {
            PetDockCenter.shared.hideDockOnly()
            return
        }
        runtime?.hide()
    }

    /// 仅快捷栏模式的栏宽：沿用当前皮肤与尺寸对应的桌宠窗口宽度。
    private func dockWidthForCurrentSetting() -> CGFloat {
        let settings = PetSettings.shared
        let bongo = settings.kind == .bongoCat && settings.live2DMode
            && PetLive2DBridge.isBongoModel(settings.live2dModel)
        return PetGeometry.windowSize(for: settings.size,
                                      bongoCat: bongo,
                                      keyCat: settings.kind == .keyCat).width
    }

    private func applyDockOnly(_ enabled: Bool) {
        if enabled {
            guard !PetDockCenter.shared.isDockOnlyVisible else { return }
            if let runtime, runtime.isOpen { runtime.hide() }
            releaseRuntime()
            PetDockCenter.shared.enterDockOnly(width: dockWidthForCurrentSetting())
        } else {
            PetDockCenter.shared.exitDockOnly()
            if PetSettings.shared.visible {
                let runtime = ensureRuntime()
                runtime.start()
                runtime.show()
            }
        }
    }

    func menuItems() -> [NSMenuItem] {
        let parent = NSMenuItem(title: "桌面宠物", action: nil, keyEquivalent: "")
        parent.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)
        parent.identifier = NSUserInterfaceItemIdentifier("pet.root")
        let submenu = NSMenu(title: "桌面宠物")
        parent.submenu = submenu

        let petHotKey = GlobalHotKeys.shared.menuShortcut(for: "pet.toggle")
        submenu.addItem(item("打开桌宠", #selector(openFromMenu), "cat.fill", id: "pet.open",
                             key: petHotKey?.keyEquivalent ?? "",
                             modifiers: petHotKey?.modifiers ?? []))
        if let runtime, runtime.isOpen {
            submenu.addItem(item("隐藏桌宠", #selector(hideFromMenu), "eye.slash", id: "pet.hide"))
        }
        let dockOnlyItem = item("仅显示快捷栏", #selector(toggleDockOnlyFromMenu),
                                 "rectangle.grid.2x2", id: "pet.dockOnly")
        dockOnlyItem.state = PetSettings.shared.dockOnly ? .on : .off
        submenu.addItem(dockOnlyItem)
        submenu.addItem(.separator())

        let paused = item(PetSettings.shared.paused ? "继续互动" : "暂停互动",
                          #selector(togglePause), "pause.circle", id: "pet.pause")
        paused.state = PetSettings.shared.paused ? .on : .off
        submenu.addItem(paused)

        let through = item(PetSettings.shared.clickThrough ? "关闭点击穿透" : "开启点击穿透",
                           #selector(toggleClickThrough), "cursorarrow.rays", id: "pet.clickThrough")
        through.state = PetSettings.shared.clickThrough ? .on : .off
        submenu.addItem(through)

        let sizeItem = NSMenuItem(title: "尺寸", action: nil, keyEquivalent: "")
        sizeItem.image = NSImage(systemSymbolName: "arrow.up.left.and.arrow.down.right", accessibilityDescription: nil)
        let sizeMenu = NSMenu(title: "尺寸")
        for size in PetSize.allCases {
            let child = NSMenuItem(title: "\(size.label)号", action: #selector(changeSize(_:)), keyEquivalent: "")
            child.target = self
            child.representedObject = size.rawValue
            child.state = PetSettings.shared.size == size ? .on : .off
            sizeMenu.addItem(child)
        }
        sizeItem.submenu = sizeMenu
        submenu.addItem(sizeItem)

        submenu.addItem(.separator())
        submenu.addItem(item("重置位置", #selector(resetPosition), "arrow.uturn.backward", id: "pet.resetPosition"))
        submenu.addItem(item("桌面宠物设置…", #selector(openSettings), "gearshape", id: "pet.settings"))
        return [parent]
    }

    func settingsView() -> AnyView {
        AnyView(PetSettingsView())
    }

    private func item(_ title: String,
                      _ selector: Selector,
                      _ symbol: String,
                      id: String,
                      key: String = "",
                      modifiers: NSEvent.ModifierFlags = []) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        item.identifier = NSUserInterfaceItemIdentifier(id)
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        if !key.isEmpty {
            item.keyEquivalentModifierMask = modifiers
        }
        return item
    }

    private func ensureRuntime() -> PetRuntime {
        if let runtime { return runtime }
        let runtime = PetRuntime(settings: .shared)
        runtime.onHidden = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                guard let runtime = self.runtime, !runtime.isOpen else { return }
                self.releaseRuntime()
            }
        }
        self.runtime = runtime
        NotificationCenter.default.post(name: Self.runtimeDidChange, object: nil)
        return runtime
    }

    private func releaseRuntime() {
        runtime?.shutdown()
        runtime = nil
        NotificationCenter.default.post(name: Self.runtimeDidChange, object: nil)
    }

    @objc private func openFromMenu() {
        open()
    }

    @objc private func hideFromMenu() {
        hide()
    }

    @objc private func toggleDockOnlyFromMenu() {
        PetSettings.shared.dockOnly.toggle()
    }

    @objc private func togglePause() {
        PetSettings.shared.paused.toggle()
    }

    @objc private func toggleClickThrough() {
        PetSettings.shared.clickThrough.toggle()
    }

    @objc private func changeSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let size = PetSize(rawValue: raw) else { return }
        if let runtime {
            runtime.setSize(size)
        } else {
            PetSettings.shared.size = size
        }
    }

    @objc func resetPosition() {
        PetSettings.shared.resetPosition()
        if PetSettings.shared.dockOnly {
            PetDockCenter.shared.enterDockOnly(width: dockWidthForCurrentSetting())
            return
        }
        if let runtime, runtime.isOpen {
            runtime.resetPosition()
        }
    }

    @objc private func openSettings() {
        MenuBarController.shared.openSettings(tab: .pet)
    }
}
