import AppKit
import XCTest
@testable import MacAppControlDeck

@MainActor
final class K380ShortcutTests: XCTestCase {
    func testExistingMenuAddsK380OnceAndKeepsUserOrder() throws {
        let suite = "K380ShortcutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "menu.defaults.v1")
        defaults.set(["sketch.open"], forKey: "menu.pinned")

        let menu = MenuCustomization(defaults: defaults)
        XCTAssertEqual(menu.pinnedIDs(), ["sketch.open", "k380.open"])
        XCTAssertEqual(MenuCustomization(defaults: defaults).pinnedIDs(), menu.pinnedIDs())

        menu.togglePin("k380.open")
        XCTAssertEqual(MenuCustomization(defaults: defaults).pinnedIDs(), ["sketch.open"])
    }

    func testRestoreCommandAndStatusBarIconAreAvailableByDefault() throws {
        let submenu = try XCTUnwrap(K380Module.shared.menuItems().first?.submenu)
        let command = try XCTUnwrap(submenu.items.first { $0.identifier?.rawValue == "k380.open" })
        XCTAssertEqual(command.action, #selector(K380Module.restore))
        XCTAssertTrue(command.target === K380Module.shared)

        let entry = K380StatusBarEntry()
        XCTAssertEqual(entry.moduleID, K380Module.shared.id)
        XCTAssertTrue(entry.defaultVisible)
        let view = try XCTUnwrap(entry.makeView() as? NSImageView)
        XCTAssertNotNil(view.image)
        XCTAssertEqual(view.toolTip, "点击恢复标准 F1～F12")
    }
}
