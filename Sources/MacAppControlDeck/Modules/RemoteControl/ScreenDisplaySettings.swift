import Combine
import Foundation

/// 副屏显示设置：字号尺寸、桌宠模式/宠物/随机间隔、屏幕常亮。
/// 全部由 Mac 端统一配置并下发给副屏，副屏页面本身不再提供设置入口。
struct ScreenDisplayConfig: Codable, Equatable {
    var size: String
    var petMode: String
    var petId: String
    var petInterval: Int
    var keepAwake: Bool
    /// 递增计数：PC 端点「立即换一只」时 +1，副屏据此触发换宠。
    var petSwitchNonce: Int
    /// 是否在副屏显示底部宠物卡片（横屏才出现；竖屏本来就隐藏）。
    var petVisible: Bool = true
    /// 宠物是否随环境变化（时间 / 天气 / 下班倒计时）；关闭后只有待机走路。
    var petLive: Bool = true
    /// 副屏页面主题：`auto` 跟随场景与天气，否则锁定 9 套主题之一。
    var theme: String = "auto"

    static let `default` = ScreenDisplayConfig(size: "m",
                                                petMode: "fixed",
                                                petId: "cat",
                                                petInterval: 60,
                                                keepAwake: true,
                                                petSwitchNonce: 0)

    static let validSizes = ["s", "m", "l"]
    static let validPetIDs = ["cat", "dog", "robot", "capybara"]
    static let validIntervals = [30, 60, 300, 900]
    /// `auto` + 副屏页面全部主题；与 ScreenHTML 的 data-theme 块保持同步（测试校验）。
    static let validThemes = ["auto", "morning", "metro", "office-am", "office-noon",
                              "office-pm", "office-golden", "office-overtime",
                              "rain", "snow", "mist", "dusk", "dark"]

    var normalized: ScreenDisplayConfig {
        var value = self
        if !Self.validSizes.contains(value.size) { value.size = "m" }
        if value.petMode != "random" { value.petMode = "fixed" }
        if !Self.validPetIDs.contains(value.petId) { value.petId = "cat" }
        if !Self.validIntervals.contains(value.petInterval) { value.petInterval = 60 }
        if !Self.validThemes.contains(value.theme) { value.theme = "auto" }
        return value
    }
}

final class ScreenDisplaySettings: ObservableObject {
    static let shared = ScreenDisplaySettings()

    private enum Key {
        static let size = "screen.display.size"
        static let petMode = "screen.display.pet.mode"
        static let petId = "screen.display.pet.id"
        static let petInterval = "screen.display.pet.interval"
        static let keepAwake = "screen.display.keepAwake"
        static let petSwitchNonce = "screen.display.petSwitchNonce"
        static let petVisible = "screen.display.pet.visible"
        static let petLive = "screen.display.pet.live"
        static let theme = "screen.display.theme"
    }

    private let defaults: UserDefaults
    private var loading = true

    @Published var size: String { didSet { save(Key.size, size) } }
    @Published var petMode: String { didSet { save(Key.petMode, petMode) } }
    @Published var petId: String { didSet { save(Key.petId, petId) } }
    @Published var petInterval: Int { didSet { save(Key.petInterval, petInterval) } }
    @Published var keepAwake: Bool { didSet { save(Key.keepAwake, keepAwake) } }
    @Published var petSwitchNonce: Int { didSet { save(Key.petSwitchNonce, petSwitchNonce) } }
    @Published var petVisible: Bool { didSet { save(Key.petVisible, petVisible) } }
    @Published var petLive: Bool { didSet { save(Key.petLive, petLive) } }
    @Published var theme: String { didSet { save(Key.theme, theme) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let fallback = ScreenDisplayConfig.default
        size = defaults.string(forKey: Key.size) ?? fallback.size
        petMode = defaults.string(forKey: Key.petMode) ?? fallback.petMode
        petId = defaults.string(forKey: Key.petId) ?? fallback.petId
        let storedInterval = defaults.integer(forKey: Key.petInterval)
        petInterval = storedInterval == 0 ? fallback.petInterval : storedInterval
        keepAwake = defaults.object(forKey: Key.keepAwake) as? Bool ?? fallback.keepAwake
        petSwitchNonce = defaults.integer(forKey: Key.petSwitchNonce)
        petVisible = defaults.object(forKey: Key.petVisible) as? Bool ?? fallback.petVisible
        petLive = defaults.object(forKey: Key.petLive) as? Bool ?? fallback.petLive
        theme = defaults.string(forKey: Key.theme) ?? fallback.theme
        loading = false
    }

    var config: ScreenDisplayConfig {
        ScreenDisplayConfig(size: size,
                            petMode: petMode,
                            petId: petId,
                            petInterval: petInterval,
                            keepAwake: keepAwake,
                            petSwitchNonce: petSwitchNonce,
                            petVisible: petVisible,
                            petLive: petLive,
                            theme: theme).normalized
    }

    /// PC 端「立即换一只」：固定模式下直接切到下一只；随机模式下递增 nonce 让副屏换一只。
    func requestPetSwitch() {
        if petMode == "fixed", let index = ScreenDisplayConfig.validPetIDs.firstIndex(of: petId) {
            petId = ScreenDisplayConfig.validPetIDs[(index + 1) % ScreenDisplayConfig.validPetIDs.count]
        }
        petSwitchNonce += 1
    }

    private func save(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
        guard !loading else { return }
        ScreenEventHub.notifyChange()
    }
}
