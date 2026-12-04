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

    // MARK: - 仅栏模式整条栏拖动

    func testBarDragOnlyArmsInDockOnly() {
        XCTAssertTrue(PetDockBarDrag.arms(dockOnly: true), "仅快捷栏模式下整条栏都能拖")
        XCTAssertFalse(PetDockBarDrag.arms(dockOnly: false), "普通桌宠模式栏跟桌宠走")
    }

    func testBarDragKeepsSmallMoveAsClick() {
        let start = CGPoint(x: 100, y: 100)
        XCTAssertFalse(PetDockBarDrag.exceededThreshold(from: start, to: CGPoint(x: 102, y: 101)),
                       "小位移仍算点击，图标要能正常打开")
        XCTAssertTrue(PetDockBarDrag.exceededThreshold(from: start, to: CGPoint(x: 104, y: 100)))
    }

    // MARK: - 单行溢出横向滚动

    func testScrollOffsetStaysInsideLimit() {
        let scroll = PetDockScroll()
        scroll.setLimit(120)
        scroll.scroll(by: -80)
        XCTAssertEqual(scroll.offset, -80, accuracy: 0.5)
        scroll.scroll(by: -80)
        XCTAssertEqual(scroll.offset, -120, accuracy: 0.5, "不能滚出内容末端")
        scroll.scroll(by: 300)
        XCTAssertEqual(scroll.offset, 0, accuracy: 0.5, "不能滚到第一格左边")
    }

    func testScrollResetsWhenLimitDisappears() {
        let scroll = PetDockScroll()
        scroll.setLimit(60)
        scroll.scroll(by: -60)
        scroll.setLimit(0)
        XCTAssertEqual(scroll.offset, 0, accuracy: 0.5, "换行模式或内容不再溢出时回到起点")
    }

    // MARK: - 屏幕边缘落点

    private var screen: NSRect { NSRect(x: 0, y: 0, width: 1440, height: 900) }

    func testDockSitsBelowPetWhenRoom() {
        let pet = NSRect(x: 600, y: 500, width: 400, height: 300)
        let origin = PetDockPlacement.origin(petFrame: pet,
                                             dockSize: NSSize(width: 300, height: 80),
                                             visibleFrame: screen)
        XCTAssertEqual(origin.y, 500 - 80, accuracy: 0.5)
        XCTAssertEqual(origin.x, 650, accuracy: 0.5)
    }

    func testDockFlipsAboveWhenBottomEdge() {
        let pet = NSRect(x: 600, y: 10, width: 400, height: 300)
        let origin = PetDockPlacement.origin(petFrame: pet,
                                             dockSize: NSSize(width: 300, height: 80),
                                             visibleFrame: screen)
        XCTAssertEqual(origin.y, 310, accuracy: 0.5, "下方放不下时贴到桌宠上方")
        XCTAssertGreaterThanOrEqual(origin.y, screen.minY + PetDockPlacement.margin)
    }

    func testDockClampsInsideScreenEdges() {
        let petRight = NSRect(x: 1300, y: 500, width: 140, height: 200)
        let right = PetDockPlacement.origin(petFrame: petRight,
                                            dockSize: NSSize(width: 300, height: 80),
                                            visibleFrame: screen)
        XCTAssertLessThanOrEqual(right.x + 300, screen.maxX - PetDockPlacement.margin + 0.5,
                                 "右边不能贴死屏幕")

        let petLeft = NSRect(x: -20, y: 500, width: 140, height: 200)
        let left = PetDockPlacement.origin(petFrame: petLeft,
                                           dockSize: NSSize(width: 300, height: 80),
                                           visibleFrame: screen)
        XCTAssertGreaterThanOrEqual(left.x, screen.minX + PetDockPlacement.margin - 0.5,
                                    "左边要留内缩，最外一格才点得到")
    }

    func testDockNeverLeavesScreenAtBottom() {
        let pet = NSRect(x: 600, y: -50, width: 400, height: 300)
        let origin = PetDockPlacement.origin(petFrame: pet,
                                             dockSize: NSSize(width: 300, height: 80),
                                             visibleFrame: screen)
        XCTAssertGreaterThanOrEqual(origin.y, screen.minY + PetDockPlacement.margin - 0.5)
    }

    // MARK: - 仅快捷栏模式

    func testClampOriginKeepsDockOnScreen() {
        let size = NSSize(width: 420, height: 120)
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let left = PetDockPlacement.clampOrigin(NSPoint(x: -80, y: 40), dockSize: size, visibleFrame: visible)
        XCTAssertEqual(left.x, visible.minX + PetDockPlacement.margin, accuracy: 0.5)
        let right = PetDockPlacement.clampOrigin(NSPoint(x: 1400, y: 40), dockSize: size, visibleFrame: visible)
        XCTAssertEqual(right.x, visible.maxX - size.width - PetDockPlacement.margin, accuracy: 0.5)
        let bottom = PetDockPlacement.clampOrigin(NSPoint(x: 100, y: -50), dockSize: size, visibleFrame: visible)
        XCTAssertEqual(bottom.y, visible.minY + PetDockPlacement.margin, accuracy: 0.5)
    }

    func testDefaultDockOnlyOriginSitsAboveBottomDock() {
        let size = NSSize(width: 420, height: 120)
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = PetDockPlacement.defaultDockOnlyOrigin(dockSize: size, visibleFrame: visible)
        XCTAssertEqual(origin.x, visible.midX - size.width / 2, accuracy: 0.5)
        XCTAssertEqual(origin.y, visible.minY + 56, accuracy: 0.5, "默认离底 56pt，避开 macOS Dock")
    }

    func testDockOnlyModeAndAnchorPersist() {
        let suite = "pet-dock-only-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = PetSettings(defaults: defaults)
        XCTAssertFalse(settings.dockOnly)
        settings.dockOnly = true
        settings.saveDockAnchor(CGPoint(x: 0.25, y: 0.4), for: "screenA")

        let reloaded = PetSettings(defaults: defaults)
        XCTAssertTrue(reloaded.dockOnly)
        XCTAssertEqual(reloaded.savedDockAnchor(for: "screenA")?.x ?? -1, 0.25, accuracy: 0.001)
        XCTAssertEqual(reloaded.savedDockAnchor(for: "screenA")?.y ?? -1, 0.4, accuracy: 0.001)
    }
}
