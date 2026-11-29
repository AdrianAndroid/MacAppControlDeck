import XCTest
@testable import MacAppControlDeck

final class ScreenCapsuleSettingsTests: XCTestCase {

    // MARK: - 作息表校验

    func testDefaultScheduleIsValid() throws {
        let schedule = try CapsuleSchedule.default.validated()
        XCTAssertEqual(schedule.starts, [510, 570, 600, 720, 840, 1260, 1290])
        XCTAssertEqual(schedule.starts.count, CapsuleSchedule.stageCount)
    }

    func testDefaultDurationsCoverWholeDay() {
        let durations = CapsuleSchedule.default.durations
        XCTAssertEqual(durations.count, CapsuleSchedule.stageCount)
        XCTAssertEqual(durations.reduce(0, +), 1440)
        XCTAssertEqual(durations[0], 60)    // 08:30 → 09:30
        XCTAssertEqual(durations[6], 660)   // 21:30 → 次日 08:30 跨夜 11 小时
    }

    func testNormalizePadsAndClampsWithoutSorting() {
        let normalized = CapsuleSchedule.normalize([-30, 5000, 600])
        XCTAssertEqual(normalized.starts.count, CapsuleSchedule.stageCount)
        XCTAssertEqual(normalized.starts[0], 0)
        XCTAssertEqual(normalized.starts[1], 1439)
        XCTAssertEqual(normalized.starts[2], 600)
        // 补位以最后一段为基准递增，不重排已有顺序
        XCTAssertGreaterThanOrEqual(normalized.starts[3], normalized.starts[2])
    }

    func testRejectsNonIncreasing() {
        var starts = CapsuleSchedule.defaultStarts
        starts[3] = starts[2]
        XCTAssertThrowsError(try CapsuleSchedule(starts: starts).validated()) { error in
            guard case CapsuleSchedule.ValidationError.notIncreasing(let index) = error else {
                return XCTFail("期望 notIncreasing，实际 \(error)")
            }
            XCTAssertEqual(index, 3)
        }
    }

    func testRejectsTooShortSegment() {
        var starts = CapsuleSchedule.defaultStarts
        starts[1] = starts[0] + 5      // 只有 5 分钟
        XCTAssertThrowsError(try CapsuleSchedule(starts: starts).validated()) { error in
            guard case CapsuleSchedule.ValidationError.segmentTooShort(let index, let minutes) = error else {
                return XCTFail("期望 segmentTooShort，实际 \(error)")
            }
            XCTAssertEqual(index, 0)
            XCTAssertEqual(minutes, 5)
        }
    }

    func testRejectsTooShortWrappingSegment() {
        var starts = CapsuleSchedule.defaultStarts
        starts[0] = 1439 - 5           // 最后一段跨夜只剩 6 分钟
        XCTAssertThrowsError(try CapsuleSchedule(starts: starts).validated())
    }

    func testRejectsWrongCount() {
        XCTAssertThrowsError(try CapsuleSchedule(starts: [510, 570]).validated()) { error in
            guard case CapsuleSchedule.ValidationError.wrongCount(let count) = error else {
                return XCTFail("期望 wrongCount，实际 \(error)")
            }
            XCTAssertEqual(count, 2)
        }
    }

    // MARK: - 配置归一化

    func testConfigNormalizesInvalidModuleAndHeight() {
        let config = ScreenCapsuleConfig(module: "moon", height: "xl", starts: [1]).normalized
        XCTAssertEqual(config.module, ScreenCapsuleConfig.modulePets)
        XCTAssertEqual(config.height, "m")
        XCTAssertEqual(config.starts.count, CapsuleSchedule.stageCount)
        XCTAssertEqual(config.dockHeightValue, 120)
    }

    func testConfigNormalizesInvalidRadius() {
        let config = ScreenCapsuleConfig(module: "capsule", height: "m", radius: "huge",
                                         starts: CapsuleSchedule.defaultStarts).normalized
        XCTAssertEqual(config.radius, "pill", "未知圆角回落成全圆")
    }

    func testDefaultRadiusIsPill() {
        XCTAssertEqual(ScreenCapsuleConfig.default.radius, "pill")
        XCTAssertEqual(ScreenCapsuleConfig(module: "capsule", height: "m",
                                           radius: "card", starts: CapsuleSchedule.defaultStarts).radius, "card")
    }

    func testDecodingWithoutRadiusFallsBackToPill() throws {
        let json = #"{"module":"capsule","height":"l","starts":[510,570,600,720,840,1260,1290]}"#
        let config = try JSONDecoder().decode(ScreenCapsuleConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.radius, "pill")
        XCTAssertEqual(config.height, "l")
    }

    func testHeightTiers() {
        XCTAssertEqual(ScreenCapsuleConfig(module: "capsule", height: "s",
                                           starts: CapsuleSchedule.defaultStarts).dockHeightValue, 104)
        XCTAssertEqual(ScreenCapsuleConfig(module: "capsule", height: "l",
                                           starts: CapsuleSchedule.defaultStarts).dockHeightValue, 150)
    }

    // MARK: - 设置对象

    func testSettingsRejectsInvalidUpdateAndKeepsOldValue() throws {
        let defaults = UserDefaults(suiteName: "capsule.test.\(UUID().uuidString)")!
        let settings = ScreenCapsuleSettings(defaults: defaults)
        let original = settings.starts

        var bad = original
        bad[2] = bad[1] - 1
        XCTAssertThrowsError(try settings.updateSchedule(bad))
        XCTAssertEqual(settings.starts, original, "非法输入必须保留旧作息")
    }

    func testSettingsAcceptsValidUpdateAndPersists() throws {
        let name = "capsule.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        let settings = ScreenCapsuleSettings(defaults: defaults)
        let shifted = original()

        try settings.updateSchedule(shifted)
        XCTAssertEqual(settings.starts, shifted)

        let reloaded = ScreenCapsuleSettings(defaults: UserDefaults(suiteName: name)!)
        XCTAssertEqual(reloaded.starts, shifted)
    }

    func testUpdateStageValidatesWholeTable() throws {
        let defaults = UserDefaults(suiteName: "capsule.test.\(UUID().uuidString)")!
        let settings = ScreenCapsuleSettings(defaults: defaults)
        let original = settings.starts

        XCTAssertThrowsError(try settings.updateStage(1, minuteOfDay: original[0] - 1))
        XCTAssertEqual(settings.starts, original)

        try settings.updateStage(1, minuteOfDay: original[0] + 20)
        XCTAssertEqual(settings.starts[1], original[0] + 20)
    }

    func testAlignToOffWorkShiftsByStartMinute() {
        let defaults = UserDefaults(suiteName: "capsule.test.\(UUID().uuidString)")!
        let settings = ScreenCapsuleSettings(defaults: defaults)
        let offWork = OffWorkConfig(enabled: true, startMinute: 10 * 60, endMinute: 19 * 60,
                                    showSeconds: true, showInPortrait: false)
        settings.alignToOffWork(offWork)
        // 第二段（上班通勤）对齐到上班时间
        XCTAssertEqual(settings.starts[1], 10 * 60)
        XCTAssertNoThrow(try CapsuleSchedule(starts: settings.starts).validated())
    }

    private func original() -> [Int] {
        [520, 580, 610, 730, 850, 1270, 1300]
    }
}
