import Combine
import Foundation

/// 副屏第二套模块「时间胶囊」的作息表。
///
/// 七段只存每段的起始钟点（一天内的分钟数），最后一段自动跨夜回到第一段。
/// 校验规则与引擎一致：**严格递增、每段至少 10 分钟**，不合法就拒绝写入，绝不静默排序。
struct CapsuleSchedule: Equatable, Sendable {
    static let stageCount = 7
    static let stageNames = ["起床", "上班通勤", "上午工作", "午休", "下午工作", "下班通勤", "回家休息"]
    static let defaultStarts = [8 * 60 + 30, 9 * 60 + 30, 10 * 60, 12 * 60, 14 * 60, 21 * 60, 21 * 60 + 30]
    /// 每段最短时长（分钟）。
    static let minSegment = 10

    var starts: [Int]

    enum ValidationError: LocalizedError, Equatable {
        case wrongCount(Int)
        case outOfRange(index: Int, value: Int)
        case notIncreasing(index: Int)
        case segmentTooShort(index: Int, minutes: Int)

        var errorDescription: String? {
            switch self {
            case .wrongCount(let count):
                return "作息需要 \(CapsuleSchedule.stageCount) 段，当前 \(count) 段"
            case .outOfRange(let index, let value):
                return "第 \(index + 1) 段「\(CapsuleSchedule.stageNames[safe: index] ?? "")」的 \(Self.text(value)) 超出 00:00–23:59"
            case .notIncreasing(let index):
                return "第 \(index + 1) 段「\(CapsuleSchedule.stageNames[safe: index] ?? "")」必须晚于上一段"
            case .segmentTooShort(let index, let minutes):
                return "第 \(index + 1) 段「\(CapsuleSchedule.stageNames[safe: index] ?? "")」只有 \(minutes) 分钟，至少要 \(CapsuleSchedule.minSegment) 分钟"
            }
        }

        private static func text(_ minutes: Int) -> String {
            let value = ((minutes % 1440) + 1440) % 1440
            return String(format: "%02d:%02d", value / 60, value % 60)
        }
    }

    static let `default` = CapsuleSchedule(starts: defaultStarts)

    /// 把任意输入收敛到「7 个 0…1439 的整数」，只做钳制不做排序。
    static func normalize(_ raw: [Int]) -> CapsuleSchedule {
        var values = Array(raw.prefix(stageCount))
        while values.count < stageCount {
            values.append(values.last ?? (defaultStarts[values.count] + 60))
        }
        values = values.map { min(1439, max(0, $0)) }
        return CapsuleSchedule(starts: values)
    }

    /// 严格校验；不合法抛错，调用方据此提示并保留旧值。
    func validated() throws -> CapsuleSchedule {
        guard starts.count == Self.stageCount else {
            throw ValidationError.wrongCount(starts.count)
        }
        for (index, value) in starts.enumerated() where !(0..<1440).contains(value) {
            throw ValidationError.outOfRange(index: index, value: value)
        }
        for index in 1..<starts.count where starts[index] <= starts[index - 1] {
            throw ValidationError.notIncreasing(index: index)
        }
        for index in starts.indices {
            let next = index == starts.count - 1 ? starts[0] + 1440 : starts[index + 1]
            let minutes = next - starts[index]
            if minutes < Self.minSegment {
                throw ValidationError.segmentTooShort(index: index, minutes: minutes)
            }
        }
        return self
    }

    /// 每段时长（分钟），最后一段跨夜。
    var durations: [Int] {
        starts.indices.map { index in
            let next = index == starts.count - 1 ? starts[0] + 1440 : starts[index + 1]
            return next - starts[index]
        }
    }
}

/// 副屏模块配置：桌宠 / 时间胶囊二选一，胶囊高度三档，作息表七段。
struct ScreenCapsuleConfig: Codable, Equatable {
    static let modulePets = "pets"
    static let moduleCapsule = "capsule"

    /// 当前副屏模块：`pets`（桌宠 + 下班倒计时）或 `capsule`（时间胶囊）。
    var module: String
    /// 胶囊高度档位：s / m / l → 104 / 120 / 150 px。
    var height: String
    /// 胶囊圆角：pill（全圆）/ card（与其它卡片一致）/ soft（小圆角）。
    var radius: String = "pill"
    /// 七段起始钟点（分钟）。
    var starts: [Int]

    static let validModules = [modulePets, moduleCapsule]
    static let validHeights = ["s", "m", "l"]
    static let validRadii = ["pill", "card", "soft"]
    static let radiusLabels = ["pill": "全圆", "card": "与卡片一致", "soft": "小圆角"]
    static let heightLabels = ["s": "低（104）", "m": "中（120）", "l": "高（150）"]
    static let dockHeight: [String: Int] = ["s": 104, "m": 120, "l": 150]

    static let `default` = ScreenCapsuleConfig(module: modulePets,
                                               height: "m",
                                               radius: "pill",
                                               starts: CapsuleSchedule.defaultStarts)

    init(module: String, height: String, radius: String = "pill", starts: [Int]) {
        self.module = module
        self.height = height
        self.radius = radius
        self.starts = starts
    }

    /// 老客户端的响应里没有 `radius`，解码时按「全圆」兜底，避免整包解析失败。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        module = try container.decode(String.self, forKey: .module)
        height = try container.decode(String.self, forKey: .height)
        radius = try container.decodeIfPresent(String.self, forKey: .radius) ?? "pill"
        starts = try container.decode([Int].self, forKey: .starts)
    }

    var normalized: ScreenCapsuleConfig {
        var value = self
        if !Self.validModules.contains(value.module) { value.module = Self.modulePets }
        if !Self.validHeights.contains(value.height) { value.height = "m" }
        if !Self.validRadii.contains(value.radius) { value.radius = "pill" }
        value.starts = CapsuleSchedule.normalize(value.starts).starts
        return value
    }

    var dockHeightValue: Int { Self.dockHeight[height] ?? 120 }
}

final class ScreenCapsuleSettings: ObservableObject {
    static let shared = ScreenCapsuleSettings()

    private enum Key {
        static let module = "screen.capsule.module"
        static let height = "screen.capsule.height"
        static let radius = "screen.capsule.radius"
        static let starts = "screen.capsule.starts"
    }

    private let defaults: UserDefaults
    private var loading = true

    @Published var module: String { didSet { save(Key.module, module) } }
    @Published var height: String { didSet { save(Key.height, height) } }
    @Published var radius: String { didSet { save(Key.radius, radius) } }
    @Published var starts: [Int] { didSet { save(Key.starts, starts) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let fallback = ScreenCapsuleConfig.default
        let storedModule = defaults.string(forKey: Key.module) ?? fallback.module
        module = ScreenCapsuleConfig.validModules.contains(storedModule) ? storedModule : ScreenCapsuleConfig.modulePets
        let storedHeight = defaults.string(forKey: Key.height) ?? fallback.height
        height = ScreenCapsuleConfig.validHeights.contains(storedHeight) ? storedHeight : "m"
        let storedRadius = defaults.string(forKey: Key.radius) ?? fallback.radius
        radius = ScreenCapsuleConfig.validRadii.contains(storedRadius) ? storedRadius : "pill"
        if let stored = defaults.array(forKey: Key.starts) as? [Int], stored.count == CapsuleSchedule.stageCount {
            starts = CapsuleSchedule.normalize(stored).starts
        } else {
            starts = fallback.starts
        }
        loading = false
    }

    var config: ScreenCapsuleConfig {
        ScreenCapsuleConfig(module: module, height: height, radius: radius, starts: starts).normalized
    }

    /// 整表替换：先校验再落盘。非法输入抛错且不改动现有作息。
    func updateSchedule(_ raw: [Int]) throws {
        let candidate = try CapsuleSchedule.normalize(raw).validated()
        starts = candidate.starts
    }

    /// 单段修改（设置页逐个改时间时用）：同样走整表校验。
    func updateStage(_ index: Int, minuteOfDay: Int) throws {
        guard starts.indices.contains(index) else {
            throw CapsuleSchedule.ValidationError.wrongCount(starts.count)
        }
        var candidate = starts
        candidate[index] = minuteOfDay
        try updateSchedule(candidate)
    }

    func resetSchedule() {
        starts = CapsuleSchedule.defaultStarts
    }

    /// 按当前上班时间对齐：保留七段结构，把第二段（上班通勤）起始时间对齐到上班时间。
    /// 仅做时间平移，不做重排；平移后仍然合法才写入。
    func alignToOffWork(_ offWork: OffWorkConfig) {
        let shift = offWork.startMinute - starts[1]
        guard shift != 0 else { return }
        let shifted = starts.map { min(1439, max(0, $0 + shift)) }
        if let candidate = try? CapsuleSchedule.normalize(shifted).validated() {
            starts = candidate.starts
        }
    }

    private func save(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
        guard !loading else { return }
        ScreenEventHub.notifyChange()
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
