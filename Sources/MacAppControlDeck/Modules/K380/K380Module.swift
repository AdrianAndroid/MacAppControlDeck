import AppKit
import SwiftUI

@MainActor
final class K380Module: FeatureModule {
    static let shared = K380Module()

    let id = "k380"
    let title = "K380 功能键"
    let summary = "将已连接的 Logitech K380 顶排恢复为标准 F1～F12。"
    let systemImage = "keyboard"
    let defaultEnabled = true
    private var tool: Process?

    func start() {}
    func stop() {}

    func menuItems() -> [NSMenuItem] {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.identifier = NSUserInterfaceItemIdentifier("k380.root")
        parent.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)

        let submenu = NSMenu(title: title)
        let restoreItem = NSMenuItem(title: "恢复标准 F1～F12", action: #selector(restore), keyEquivalent: "")
        restoreItem.target = self
        restoreItem.identifier = NSUserInterfaceItemIdentifier("k380.open")
        submenu.addItem(restoreItem)

        let settingsItem = NSMenuItem(title: "K380 功能键设置…", action: #selector(openSettings), keyEquivalent: "")
        settingsItem.target = self
        settingsItem.identifier = NSUserInterfaceItemIdentifier("k380.settings")
        submenu.addItem(settingsItem)
        parent.submenu = submenu
        return [parent]
    }

    func settingsView() -> AnyView {
        AnyView(Form {
            Section(title) {
                Text(summary)
                Button("恢复标准 F1～F12") { self.restore() }
                    .disabled(!ModuleRegistry.shared.isEnabled(id))
            }
        }.formStyle(.grouped))
    }

    @objc private func openSettings() {
        MenuBarController.shared.openSettings(tab: .k380)
    }

    @objc func restore() {
        guard ModuleRegistry.shared.isEnabled(id), tool == nil else { return }
        #if arch(arm64)
        let filename = "openlogi-arm64"
        #else
        let filename = "openlogi-x86_64"
        #endif
        guard let executable = Bundle.module.url(forResource: filename, withExtension: nil, subdirectory: "K380"),
              FileManager.default.isExecutableFile(atPath: executable.path) else {
            showResult("找不到可执行的 K380 设置工具。")
            return
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = ["diag", "fn-inversion", "--direct", "046d:b342", "--mode", "standard"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            let success = finished.terminationReason == .exit && finished.terminationStatus == 0
            Task { @MainActor in
                self?.tool = nil
                self?.showResult(success
                    ? "K380 已启用标准 F1～F12。"
                    : "恢复失败。请确认 K380 已连接，并检查 macOS 的输入监控权限。")
            }
        }
        tool = process
        do {
            try process.run()
        } catch {
            tool = nil
            showResult(error.localizedDescription)
        }
    }

    private func showResult(_ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
