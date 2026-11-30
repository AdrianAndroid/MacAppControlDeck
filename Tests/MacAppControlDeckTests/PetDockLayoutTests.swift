import XCTest
@testable import MacAppControlDeck

@MainActor
final class PetDockLayoutTests: XCTestCase {
    private let tile: CGFloat = 36
    private let spacing: CGFloat = 2
    private let padding: CGFloat = 4

    private func target(_ contentX: CGFloat, appCount: Int, hasRefresh: Bool) -> PetDockHitTarget? {
        PetDockLayout.target(contentX: contentX,
                             padding: padding,
                             tile: tile,
                             spacing: spacing,
                             appCount: appCount,
                             hasRefresh: hasRefresh)
    }

    func testRefreshOnlyInRunningSource() {
        XCTAssertFalse(PetDockLayout.hasRefresh(source: .deckApps))
        XCTAssertTrue(PetDockLayout.hasRefresh(source: .runningApps))
    }

    func testTileCountIncludesRefreshTile() {
        XCTAssertEqual(PetDockLayout.tileCount(appCount: 3, hasRefresh: false), 3)
        XCTAssertEqual(PetDockLayout.tileCount(appCount: 3, hasRefresh: true), 4)
        XCTAssertEqual(PetDockLayout.tileCount(appCount: 0, hasRefresh: false), 0)
    }

    func testFirstTileIsRefreshWhenPresent() {
        XCTAssertEqual(target(padding + tile / 2, appCount: 3, hasRefresh: true), .refresh)
        XCTAssertEqual(target(padding + tile / 2, appCount: 3, hasRefresh: false), .app(0))
    }

    func testRefreshShiftsAppIndexes() {
        let secondCenter = padding + tile + spacing + tile / 2
        XCTAssertEqual(target(secondCenter, appCount: 3, hasRefresh: true), .app(0))

        let thirdCenter = padding + (tile + spacing) * 2 + tile / 2
        XCTAssertEqual(target(thirdCenter, appCount: 3, hasRefresh: true), .app(1))

        let fourthCenter = padding + (tile + spacing) * 3 + tile / 2
        XCTAssertEqual(target(fourthCenter, appCount: 3, hasRefresh: true), .app(2))
    }

    func testNoHitInGapOrOutside() {
        XCTAssertNil(target(padding - 1, appCount: 2, hasRefresh: false))
        XCTAssertNil(target(padding + tile + 1, appCount: 2, hasRefresh: false))
        XCTAssertNil(target(padding + (tile + spacing) * 2 + tile / 2, appCount: 2, hasRefresh: false))
        XCTAssertNil(target(padding + (tile + spacing) * 4 + tile / 2, appCount: 3, hasRefresh: true))
    }

    func testContentWidthCountsRefreshTile() {
        let metrics = PetDockMetrics(size: .medium, width: 0)
        let appsWidth = metrics.contentWidth(count: 2)
        let withRefresh = metrics.contentWidth(count: PetDockLayout.tileCount(appCount: 2, hasRefresh: true))
        XCTAssertEqual(withRefresh - appsWidth, metrics.tile + metrics.spacing)
    }
}
