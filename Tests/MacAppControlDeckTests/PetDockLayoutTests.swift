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

    // MARK: - 换行模式

    private var wrapMetrics: PetDockMetrics { PetDockMetrics(size: .medium, width: 200) }

    func testColumnsFillPetWidth() {
        // 200pt 宽、36 格 + 2 间距、左右各 4：可用 192 → 5 列
        XCTAssertEqual(wrapMetrics.columns(count: 12), 5)
        // 图标少于列数时按图标数收敛
        XCTAssertEqual(wrapMetrics.columns(count: 3), 3)
        // 宽度未知时不硬挤成一行以外的奇怪值
        XCTAssertEqual(PetDockMetrics(size: .medium, width: 0).columns(count: 4), 4)
    }

    func testRowsAndHeightGrowWithWrap() {
        let metrics = wrapMetrics
        XCTAssertEqual(metrics.rows(count: 12), 3)
        XCTAssertEqual(metrics.rows(count: 5), 1)
        XCTAssertEqual(metrics.rows(count: 6), 2)
        // 单行高度保持旧值
        XCTAssertEqual(metrics.dockHeight(count: 4, wrapped: false), metrics.height)
        // 换行高度 = 行数 × 格高 + 行距 + 上下内边距
        XCTAssertEqual(metrics.dockHeight(count: 12, wrapped: true),
                       3 * metrics.tile + 2 * metrics.spacing + metrics.paddingY * 2)
    }

    func testWrappedDockWidthUsesColumns() {
        let metrics = wrapMetrics
        let width = metrics.dockWidth(count: 12, wrapped: true)
        XCTAssertEqual(width, 5 * metrics.tile + 4 * metrics.spacing + metrics.paddingX * 2)
        XCTAssertLessThanOrEqual(width, metrics.width)
        XCTAssertEqual(metrics.dockWidth(count: 3, wrapped: true),
                       3 * metrics.tile + 2 * metrics.spacing + metrics.paddingX * 2)
    }

    func testWrappedHitTargetMapsRowAndColumn() {
        let metrics = wrapMetrics
        let tile = metrics.tile, spacing = metrics.spacing
        let columns = metrics.columns(count: 12)
        let padX = metrics.paddingX, padY = metrics.paddingY

        func point(row: Int, col: Int) -> CGPoint {
            CGPoint(x: padX + CGFloat(col) * (tile + spacing) + tile / 2,
                    y: padY + CGFloat(row) * (tile + spacing) + tile / 2)
        }

        let first = PetDockLayout.wrappedTarget(content: point(row: 0, col: 0), paddingX: padX, paddingY: padY,
                                                tile: tile, spacing: spacing, appCount: 11,
                                                hasRefresh: true, columns: columns)
        XCTAssertEqual(first, .refresh)

        let sixth = PetDockLayout.wrappedTarget(content: point(row: 1, col: 0), paddingX: padX, paddingY: padY,
                                                tile: tile, spacing: spacing, appCount: 11,
                                                hasRefresh: true, columns: columns)
        XCTAssertEqual(sixth, .app(4))

        let beyond = PetDockLayout.wrappedTarget(content: point(row: 2, col: 3), paddingX: padX, paddingY: padY,
                                                 tile: tile, spacing: spacing, appCount: 11,
                                                 hasRefresh: true, columns: columns)
        XCTAssertNil(beyond, "超过总格数的热区不能命中")
    }

    func testWrapSettingDefaultsOnAndPersists() {
        let suite = "pet-dock-wrap-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = PetDockSettings(defaults: defaults, notifiesCenter: false)
        XCTAssertTrue(settings.wrapRows, "默认按桌宠宽度换行")
        settings.wrapRows = false
        XCTAssertFalse(PetDockSettings(defaults: defaults, notifiesCenter: false).wrapRows)
    }
}
