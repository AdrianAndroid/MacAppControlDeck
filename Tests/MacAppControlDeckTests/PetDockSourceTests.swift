import XCTest
@testable import MacAppControlDeck

@MainActor
final class PetDockSourceTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_700_000_000)
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "pet-dock-source-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    private func button(_ id: String, bundle: String, order: Int) -> ButtonConfig {
        ButtonConfig(id: id, name: id.uppercased(), bundleID: bundle, sortOrder: order)
    }

    private func running(_ bundle: String,
                         name: String? = nil,
                         launch: Date?,
                         pid: Int32 = 1,
                         regular: Bool = true,
                         terminated: Bool = false) -> PetDockRunningApp {
        PetDockRunningApp(bundleID: bundle,
                          name: name ?? bundle,
                          path: "/Applications/\(bundle).app",
                          launchDate: launch,
                          pid: pid,
                          isRegular: regular,
                          isTerminated: terminated)
    }

    func testSourceDefaultsToDeckApps() {
        let settings = PetDockSettings(defaults: defaults, notifiesCenter: false)
        XCTAssertEqual(settings.source, .deckApps)
    }

    func testSourcePersists() {
        let settings = PetDockSettings(defaults: defaults, notifiesCenter: false)
        settings.source = .runningApps
        let reloaded = PetDockSettings(defaults: defaults, notifiesCenter: false)
        XCTAssertEqual(reloaded.source, .runningApps)
    }

    func testDeckSourceReturnsConfiguredUntouched() {
        let configured = [button("a", bundle: "com.a", order: 0), button("b", bundle: "com.b", order: 1)]
        XCTAssertEqual(PetDockFeed.apps(for: .deckApps, configured: configured), configured)
    }

    func testAssembleFiltersBackgroundTerminatedOwnAndEmptyBundle() {
        let result = PetDockFeed.assemble(running: [
            running("com.a", launch: base),
            running("com.bg", launch: base, regular: false),
            running("com.dead", launch: base, terminated: true),
            running("", launch: base),
            running("com.own", launch: base)
        ], configured: [], excluding: ["com.own"])

        XCTAssertEqual(result.map(\.bundleID), ["com.a"])
        XCTAssertEqual(result.first?.id, "running.com.a")
        XCTAssertEqual(result.first?.kind, .app)
        XCTAssertEqual(result.first?.appPath, "/Applications/com.a.app")
    }

    func testAssembleDeduplicatesSameBundleID() {
        let result = PetDockFeed.assemble(running: [
            running("com.a", name: "Later", launch: base.addingTimeInterval(60), pid: 2),
            running("com.a", name: "Earlier", launch: base, pid: 1)
        ], configured: [], excluding: [])

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.name, "Earlier")
    }

    func testConfiguredAppsComeFirstRegardlessOfLaunchTime() {
        let result = PetDockFeed.assemble(running: [
            running("com.a", launch: base),
            running("com.b", launch: base.addingTimeInterval(100)),
            running("com.c", launch: base.addingTimeInterval(200))
        ], configured: [
            button("c", bundle: "com.c", order: 0),
            button("b", bundle: "com.b", order: 1)
        ], excluding: [])

        XCTAssertEqual(result.map(\.bundleID), ["com.c", "com.b", "com.a"])
    }

    func testUnconfiguredFallBackToLaunchOrder() {
        let result = PetDockFeed.assemble(running: [
            running("com.c", launch: base.addingTimeInterval(200)),
            running("com.a", launch: base),
            running("com.b", launch: base.addingTimeInterval(100))
        ], configured: [], excluding: [])

        XCTAssertEqual(result.map(\.bundleID), ["com.a", "com.b", "com.c"])
    }

    func testMissingLaunchDateSortsLast() {
        let result = PetDockFeed.assemble(running: [
            running("com.unknown", launch: nil),
            running("com.known", launch: base)
        ], configured: [], excluding: [])

        XCTAssertEqual(result.map(\.bundleID), ["com.known", "com.unknown"])
    }

    func testConfiguredAppNotRunningIsSkipped() {
        let result = PetDockFeed.assemble(running: [running("com.a", launch: base)],
                                          configured: [button("x", bundle: "com.x", order: 0),
                                                       button("a", bundle: "com.a", order: 1)],
                                          excluding: [])

        XCTAssertEqual(result.map(\.bundleID), ["com.a"])
        XCTAssertEqual(result.first?.id, "running.com.a")
    }

    // MARK: - 右键退出

    func testTerminatorRejectsEmptyAndUnknownBundle() {
        XCTAssertFalse(PetDockTerminator.quit(bundleID: "", force: false, apps: []))
        XCTAssertFalse(PetDockTerminator.quit(bundleID: "com.example.none", force: true, apps: []))
    }
}
