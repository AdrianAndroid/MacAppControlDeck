import AppKit
import SwiftUI

/// Clash 接入模块：把本机 Clash 以订阅二维码临时分享给局域网设备。
/// 分享能力默认不存在，只有点「生成」时开一条 10 分钟通道；关窗/到期/退出即作废。
@MainActor
final class ClashShareModule: FeatureModule {
    static let id = "clashShare"
    static let shared = ClashShareModule()

    var id: String { Self.id }
    var title: String { "Clash 接入" }
    var summary: String { "点一次生成二维码，把本机 Clash 临时分享给手机等局域网设备，10 分钟自动关闭。" }
    var systemImage: String { "qrcode" }
    var defaultEnabled: Bool { true }
    var supportsResidency: Bool { false }

    private var windowController: ClashShareWindowController?

    func start() {}

    func stop() {
        ClashShareSession.shared.invalidate()
        windowController?.shutdown()
        windowController = nil
    }

    func openShareWindow() {
        guard ModuleRegistry.shared.isEnabled(Self.id) else { return }
        if windowController == nil {
            windowController = ClashShareWindowController()
            windowController?.onClose = { [weak self] in
                Task { @MainActor in self?.windowController = nil }
            }
        }
        windowController?.show()
    }

    // MARK: - 菜单

    func menuItems() -> [NSMenuItem] {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)
        parent.identifier = NSUserInterfaceItemIdentifier("clashShare.root")

        let submenu = NSMenu(title: title)
        submenu.addItem(actionItem("生成接入二维码…", #selector(openFromMenu),
                                   image: "qrcode", id: "clashShare.open"))
        let end = actionItem("结束 Clash 分享", #selector(endShare),
                             image: "stop.circle", id: "clashShare.end")
        end.isEnabled = ClashShareSession.shared.isActive
        submenu.addItem(end)
        submenu.addItem(.separator())
        submenu.addItem(actionItem("Clash 接入设置…", #selector(openSettings),
                                   image: "gearshape", id: "clashShare.settings"))
        parent.submenu = submenu
        return [parent]
    }

    func settingsView() -> AnyView {
        AnyView(ClashShareSettingsView())
    }

    private func actionItem(_ title: String, _ selector: Selector, image: String, id: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: image, accessibilityDescription: nil)
        item.identifier = NSUserInterfaceItemIdentifier(id)
        if id == "clashShare.open" {
            item.keyEquivalent = "k"
            item.keyEquivalentModifierMask = [.command, .option]
        }
        return item
    }

    @objc private func openFromMenu() { openShareWindow() }

    @objc private func endShare() {
        ClashShareSession.shared.invalidate()
        windowController?.shutdown()
        windowController = nil
    }

    @objc private func openSettings() {
        MenuBarController.shared.openSettings(tab: .clashShare)
    }
}
