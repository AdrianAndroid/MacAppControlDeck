import JavaScriptCore
import XCTest
@testable import MacAppControlDeck

final class ScreenHTMLTests: XCTestCase {
    func testCountdownClockUsesAbsoluteEpochInNonUTCZone() throws {
        let page = ScreenHTML.content
        let start = try XCTUnwrap(page.range(of: "  var macEpochSeconds ="))
        let end = try XCTUnwrap(page.range(of: "  function loadMacTime()", range: start.upperBound..<page.endIndex))
        let context = try XCTUnwrap(JSContext())
        context.evaluateScript("""
        var window = {};
        var document = { querySelector: function () { return null; } };
        var location = { search: '' };
        function setInterval() {}
        """)
        context.evaluateScript(String(page[start.lowerBound..<end.lowerBound]))
        context.evaluateScript("""
        Date.now = function () { return 2000; };
        macEpochSeconds = 1700000000;
        macFetchedAt = 1000;
        macOffsetMinutes = 480;
        """)
        XCTAssertNil(context.exception)
        XCTAssertEqual(context.evaluateScript("deckClock.epoch()").toDouble(), 1_700_000_001)
        XCTAssertEqual(context.evaluateScript("deckClock.now().getTime() / 1000").toDouble(), 1_700_028_801)
    }

    func testContentLoadsFromResource() {
        XCTAssertFalse(ScreenHTML.content.isEmpty, "副屏 HTML 资源未加载，页面会白屏")
        XCTAssertTrue(ScreenHTML.content.contains("<!DOCTYPE html>"))
        XCTAssertTrue(ScreenHTML.content.contains("id=\"dial\""))
        XCTAssertTrue(ScreenHTML.content.contains("id=\"petBox\""))
        XCTAssertGreaterThan(ScreenHTML.content.utf8.count, 70_000)
    }

    func testVersionPlaceholderIsReplaced() {
        XCTAssertFalse(ScreenHTML.content.contains("%%SCREEN_VERSION%%"), "版本号占位符未替换")
        XCTAssertFalse(ScreenHTML.content.contains("\\(version)"), "不应残留 Swift 插值文本")
        XCTAssertTrue(ScreenHTML.content.contains(
            "<meta name=\"screen-version\" content=\"\(ScreenHTML.version)\">"
        ))
    }

    func testHeroIconAssetsLoadFromResource() {
        guard let data = ScreenHTML.iconData(named: "clear-day") else {
            return XCTFail("Meteocons 动画图标未打进资源 bundle")
        }
        let svg = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(svg.contains("viewBox=\"0 0 128 128\""))
        XCTAssertTrue(svg.contains("<animate"), "主图标应为 SMIL 动画 SVG")
    }

    func testStaticHeroIconVariantHasNoAnimation() {
        guard let data = ScreenHTML.iconData(named: "static-clear-day") else {
            return XCTFail("Meteocons 静态图标未打进资源 bundle")
        }
        let svg = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(svg.contains("viewBox=\"0 0 128 128\""))
        XCTAssertFalse(svg.contains("<animate"), "静态版本不应包含 SMIL 动画")
    }

    func testHeroIconAssetNamesAreValidated() {
        XCTAssertNil(ScreenHTML.iconData(named: "../index"))
        XCTAssertNil(ScreenHTML.iconData(named: "Clear-Day"))
        XCTAssertNil(ScreenHTML.iconData(named: "not-a-real-icon"))
    }

    func testHotColdAndDustCodesUseAnimatedAssets() {
        XCTAssertTrue(ScreenHTML.content.contains("'900': 'sun-hot'"))
        XCTAssertTrue(ScreenHTML.content.contains("'901': 'thermometer-mercury-cold'"))
        XCTAssertTrue(ScreenHTML.content.contains("'503': 'dust'"))
        XCTAssertTrue(ScreenHTML.content.contains("n >= 500 && n < 600"), "未知天气族应尽量兜底")
        XCTAssertNotNil(ScreenHTML.iconData(named: "thermometer-mercury-cold"))
        XCTAssertNotNil(ScreenHTML.iconData(named: "sun-hot"))
        XCTAssertNotNil(ScreenHTML.iconData(named: "dust"))
    }

    func testScreenReportsPresenceForDevicesPage() {
        XCTAssertTrue(ScreenHTML.content.contains("/api/screen/presence"))
        XCTAssertTrue(ScreenHTML.content.contains("SCREEN_CLIENT_KEY"))
    }


    // MARK: - 时间胶囊（第二套桌面模块）

    func testCapsuleMarkupAndEngineAreInjected() {
        XCTAssertTrue(ScreenHTML.content.contains("id=\"capsuleDock\""))
        XCTAssertTrue(ScreenHTML.content.contains("id=\"capsuleCv\""))
        XCTAssertFalse(ScreenHTML.content.contains("%%CAPSULE_ENGINE%%"), "引擎占位符未替换")
        XCTAssertTrue(ScreenHTML.content.contains("/api/screen/capsule"))
        // 引擎本体确实注入了：导出对象存在
        XCTAssertTrue(ScreenHTML.content.contains("globalThis.WDS") || ScreenHTML.content.contains("WDS"),
                      "胶囊引擎未注入，页面会画不出胶囊")
    }

    func testCapsuleModesAreMutuallyExclusive() {
        // 胶囊模式下隐藏桌宠与倒计时卡片，避免两套视觉叠在同一块位置
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-module=\"capsule\"] .pet-dock"))
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-module=\"capsule\"] .cd-dock"))
        XCTAssertTrue(ScreenHTML.content.contains("--capsule-h"))
    }

    func testThemeTokensCoverAllChromeColors() {
        // 整窗换肤依赖令牌：卡片描边、文字层级、外壳环色都必须走变量
        for token in ["--bg-2", "--ink-92", "--ink-82", "--ink-72", "--ink-38",
                      "--tint-1", "--tint-6", "--chrome-bg", "--frame-rgb", "--ring-1", "--ring-2"] {
            XCTAssertTrue(ScreenHTML.content.contains("\(token):"), "缺少主题令牌 \(token)")
        }
        // 深色默认值必须与历史取值一致，避免 pets 模式视觉漂移
        XCTAssertTrue(ScreenHTML.content.contains("--tint-1: rgba(255, 255, 255, .045)"))
        XCTAssertTrue(ScreenHTML.content.contains("--ink-92: rgba(255, 255, 255, .92)"))
        XCTAssertFalse(ScreenHTML.content.contains("--tint-1: var(--tint-1)"), "令牌不能自引用")
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-theme=\"light\"]"))
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-theme=\"dark\"]"))
        // 令牌必须同时挂到 :root：否则 html/body 的 color 拿不到覆盖值，
        // 未显式设色的元素（大号温度、继承字色的标签）在浅色主题下会保持白色、几乎看不见。
        XCTAssertTrue(ScreenHTML.content.contains(":root[data-theme=\"light\"], #frame[data-theme=\"light\"]"))
        XCTAssertTrue(ScreenHTML.content.contains("document.documentElement.dataset.theme"),
                      "换肤要同时写 html，body 继承色才会跟着变")
    }

    func testWeatherHeroAssetFollowsTheme() {
        // 主天气图标素材线稿固定黑色：深色主题反相成白色，浅色主题必须不反相，
        // 否则白图标落在浅色背景上完全看不见。
        XCTAssertTrue(ScreenHTML.content.contains("filter: var(--wx-asset-filter)"),
                      "主天气图标不能写死 invert(1)")
        XCTAssertTrue(ScreenHTML.content.contains("--wx-asset-filter: invert(1)"),
                      "深色主题默认反相成白色")
        let lightBlock = ":root[data-theme=\"light\"], #frame[data-theme=\"light\"] {"
        guard let lightRange = ScreenHTML.content.range(of: lightBlock) else {
            return XCTFail("缺少浅色主题块")
        }
        let tail = ScreenHTML.content[lightRange.lowerBound...]
        guard let end = tail.range(of: "\n  }") else {
            return XCTFail("浅色主题块没有结束")
        }
        let block = tail[..<end.upperBound]
        XCTAssertTrue(block.contains("--wx-asset-filter: none"),
                      "浅色主题必须关闭反相，图标才会是深色")
    }

    func testCapsuleModeCardsUseThemeSurfaces() {
        // 胶囊模式下三张卡要跟胶囊同一套材质：有主题化的底色 / 描边令牌
        for token in ["--card-bg", "--card-line", "--card-shadow"] {
            XCTAssertTrue(ScreenHTML.content.contains("\(token):"), "缺少卡片材质令牌 \(token)")
        }
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-module=\"capsule\"] .clock-col"))
        XCTAssertTrue(ScreenHTML.content.contains("border-radius: var(--card-radius)"))
        // pets 模式不能吃到卡片底色，否则会回归成"贴图上的方盒子"
        XCTAssertTrue(ScreenHTML.content.contains("--card-bg: transparent"))
    }

    func testCanvasColorsAreResolvedFromComputedStyle() {
        // canvas 不认 CSS 变量，必须解析成实际颜色值，否则表盘刻度会变黑
        XCTAssertFalse(ScreenHTML.content.contains("ctx.strokeStyle = major ? 'var(--"),
                       "canvas 里不能直接使用 var()")
        XCTAssertTrue(ScreenHTML.content.contains("getPropertyValue('--ink-92')"))
        // 表盘数字与指针曾经写死 #fff，浅色主题下整圈数字直接消失
        XCTAssertFalse(ScreenHTML.content.contains("ctx.fillStyle = '#fff'"),
                       "表盘颜色不能写死白色")
        XCTAssertTrue(ScreenHTML.content.contains("getPropertyValue('--ink').trim()"))
    }

    func testCapsuleRadiusTiersUseSharedCardRadius() {
        // 胶囊圆角三档：全圆 / 与卡片一致 / 小圆角；「与卡片一致」必须复用同一个卡片圆角令牌
        XCTAssertTrue(ScreenHTML.content.contains("--card-radius: calc(var(--u) * 4)"))
        XCTAssertTrue(ScreenHTML.content.contains("border-radius: var(--card-radius)"))
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-capsule-radius=\"card\"] { --capsule-radius: var(--card-radius); }"))
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-capsule-radius=\"soft\"]"))
        XCTAssertTrue(ScreenHTML.content.contains("#capsuleCv { display: block; width: 100%; height: 100%; border-radius: inherit; }"))
    }

    func testPortraitCapsuleLayoutIsGridBased() {
        // 竖屏曾经沿用 flex 百分比高度，胶囊压住月历、月历格互相叠；必须走四行 grid
        XCTAssertTrue(ScreenHTML.content.contains("grid-template-rows: calc(var(--u) * 20) auto minmax(0, 1fr) auto"))
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-module=\"capsule\"] .wx-hours { display: none !important; }"))
    }

    func testCapsuleClockIsDerivedFromWallClock() {
        // 胶囊时间必须每帧从 macWall()（表盘同一个来源）现算，不能再挂 sessionStorage 里的旧基准，
        // 否则副屏被遮挡 / 睡醒后胶囊会停在错误时刻，与表盘对不上。
        XCTAssertTrue(ScreenHTML.content.contains("var relNow = (forcedRel != null) ? forcedRel : relFromWall(wallMinutes());"))
        XCTAssertTrue(ScreenHTML.content.contains("state.t = WDS.tAt(relNow);"))
        XCTAssertTrue(ScreenHTML.content.contains("state.clockText = WDS.clockText(relNow)"))
        XCTAssertFalse(ScreenHTML.content.contains("state.t = ((baseT + (Date.now() - baseAt) / DAY) % 1 + 1) % 1;"))
        XCTAssertTrue(ScreenHTML.content.contains("var BASE_MAX_AGE = 90 * 1000;"), "旧基准必须有有效期，跨夜后丢弃")
    }

    func testClockRedrawDoesNotDependOnAnimationFrame() {
        // rAF 在窗口被遮挡 / 页面判定隐藏时会整体停掉：统一心跳（定时器驱动）给表盘与胶囊兜底
        XCTAssertTrue(ScreenHTML.content.contains("setInterval(tick, 250);"))
        XCTAssertTrue(ScreenHTML.content.contains("deckClock.onSecond(function () {\n    lastClockSecond = -1;\n    drawDial(deckClock.now());\n  });"))
        XCTAssertTrue(ScreenHTML.content.contains("if (now - lastTs < 800) { return; }"))
        XCTAssertTrue(ScreenHTML.content.contains("window.addEventListener('pageshow', forceWallRefresh);"))
    }

    func testWeatherColumnCannotOverflowItsCard() {
        // 窗口很矮时（浏览器缩放成手机比例 / 副屏窗口偏扁）天气列曾把 5 天预报压到署名上。
        // 预报块必须可收缩，块内字号跟随视口高度封顶，矮屏再收起小时条。
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-module=\"capsule\"] .wx-block { flex: 0 1 auto; min-height: 0; display: flex; flex-direction: column; }"))
        XCTAssertTrue(ScreenHTML.content.contains("font-size: min(calc(var(--u) * 2.9), 4.4vh)"))
        XCTAssertTrue(ScreenHTML.content.contains("@media (max-height: 440px) {\n    #frame[data-module=\"capsule\"] .wx-hours { display: none !important; }"))
        XCTAssertTrue(ScreenHTML.content.contains("#frame[data-module=\"capsule\"] .wx-col {\n    display: flex; flex-direction: column; min-height: 0; overflow: hidden;"))
    }

    func testAllScreenClocksShareOneTimeSource() {
        // 全屏（表盘 / 月历 / 倒计时 / 宠物 / 胶囊 / 天气时间）必须共用同一个时间源，
        // 底层只保留 macWall 一份实现，任何模块都不得自己 new Date() 或 Date.now() 取「现在」。
        XCTAssertTrue(ScreenHTML.content.contains("var deckClock = (function () {"))
        XCTAssertTrue(ScreenHTML.content.contains("window.deckClock = deckClock;"))
        XCTAssertTrue(ScreenHTML.content.contains("function wallMinutes() { return deckClock.wallMinutes(); }"))
        XCTAssertTrue(ScreenHTML.content.contains("var nowEpoch = deckClock.epoch();"))
        XCTAssertTrue(ScreenHTML.content.contains("var wall = deckClock.wallOf(date);"))
        XCTAssertFalse(ScreenHTML.content.contains("drawDial(macWall())"))
        // 月历格按 Mac 墙钟的 UTC 字段算，不混本机时区的 Date
        XCTAssertTrue(ScreenHTML.content.contains("new Date(Date.UTC(viewYear, viewMonth, 1)).getUTCDay()"))
        XCTAssertTrue(ScreenHTML.content.contains("deckClock.onSecond(function () {"))
    }

    func testPanelSupportsQRCodeAutoPairing() {
        XCTAssertTrue(PanelHTML.content.contains("autoCode"))
        XCTAssertTrue(PanelHTML.content.contains("pair"))
        XCTAssertTrue(PanelHTML.content.contains("history.replaceState"))
    }

    func testPageUsesAssetLoaderAndKeepsStaticSmallIcons() {
        XCTAssertTrue(ScreenHTML.content.contains("/screen/icons/"))
        XCTAssertTrue(ScreenHTML.content.contains("WX_HERO_ASSETS"))
        XCTAssertFalse(ScreenHTML.content.contains("wxa-"), "自写动画样式应已移除")
    }

    // MARK: - 主题体系

    private func themeBlock(_ id: String, file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let selector = ":root[data-theme=\"\(id)\"], #frame[data-theme=\"\(id)\"] {"
        guard let start = ScreenHTML.content.range(of: selector) else {
            XCTFail("缺少主题块 \(id)", file: file, line: line)
            return ""
        }
        let tail = ScreenHTML.content[start.lowerBound...]
        guard let end = tail.range(of: "\n  }") else {
            XCTFail("主题块 \(id) 没有结束", file: file, line: line)
            return ""
        }
        return String(tail[..<end.lowerBound])
    }

    private func hexToken(_ name: String, in block: String) throws -> (Double, Double, Double) {
        let pattern = "--" + name + ": #([0-9a-fA-F]{6})"
        let regex = try NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: block, range: NSRange(block.startIndex..., in: block)),
              let range = Range(match.range(at: 1), in: block) else {
            throw NSError(domain: "theme-token", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "块内未找到 \(name) 的十六进制色值"])
        }
        let hex = String(block[range])
        var value: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        return (r, g, b)
    }

    private func luminance(_ rgb: (Double, Double, Double)) -> Double {
        func channel(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(rgb.0) + 0.7152 * channel(rgb.1) + 0.0722 * channel(rgb.2)
    }

    private func contrast(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    func testScreenThemeBlocksDefineFullTokens() throws {
        let lightFamily: Set<String> = ["morning", "light", "metro", "office-am", "office-noon",
                                         "office-pm", "office-golden", "office-overtime", "rain", "snow", "mist"]
        let darkFamily: Set<String> = ["dusk", "dark"]
        let lightTokens = ["--bg:", "--bg-2:", "--ink:", "--ink-92:", "--ink-82:", "--muted:",
                           "--ink-72:", "--ink-38:", "--chrome-bg:", "--frame-rgb:",
                           "--ring-1:", "--ring-2:", "--card-bg:", "--card-line:", "--card-shadow:",
                           "--wx-asset-filter:"]
            + (1...6).map { "--tint-\($0):" }
        let darkTokens = ["--bg:", "--bg-2:", "--ink:", "--muted:", "--ring-1:", "--ring-2:",
                          "--card-bg:", "--card-line:", "--card-shadow:", "--wx-asset-filter:"]

        for id in lightFamily.union(darkFamily) {
            let block = try themeBlock(id)
            let tokens = lightFamily.contains(id) ? lightTokens : darkTokens
            for token in tokens {
                XCTAssertTrue(block.contains(token), "主题 \(id) 缺少令牌 \(token)")
            }
        }
    }

    func testScreenThemeAssetFilterFollowsFamily() throws {
        for id in ["morning", "light", "metro", "office-am", "office-noon", "office-pm",
                   "office-golden", "office-overtime", "rain", "snow", "mist"] {
            let block = try themeBlock(id)
            XCTAssertTrue(block.contains("--wx-asset-filter: none"), "浅色主题 \(id) 必须关闭图标反相")
        }
        for id in ["dusk", "dark"] {
            let block = try themeBlock(id)
            XCTAssertTrue(block.contains("--wx-asset-filter: invert(1)"), "深色主题 \(id) 必须反相为白色图标")
        }
    }

    func testScreenThemeTextContrastMeetsAA() throws {
        // ink 与 bg 的对比度：正文级别至少 4.5:1，防止再出现「看不见」的主题。
        let ids = ["morning", "light", "metro", "office-am", "office-noon", "office-pm",
                   "office-golden", "office-overtime", "rain", "snow", "mist", "dusk", "dark"]
        for id in ids {
            let block = try themeBlock(id)
            let bg = try hexToken("bg", in: block)
            let ink = try hexToken("ink", in: block)
            let ratio = contrast(bg, ink)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "主题 \(id) 的 ink/bg 对比度不足 (\(ratio))")
        }
    }

    func testScreenThemeIdsMatchSettingsSide() throws {
        // CSS 里的 data-theme 集合必须与设置侧合法值一致（auto/light 除外）。
        let regex = try NSRegularExpression(pattern: #":root\[data-theme="([a-z-]+)"\]"#)
        var cssIds = Set<String>()
        regex.enumerateMatches(in: ScreenHTML.content, range: NSRange(ScreenHTML.content.startIndex..., in: ScreenHTML.content)) { match, _, _ in
            guard let match, let r = Range(match.range(at: 1), in: ScreenHTML.content) else { return }
            cssIds.insert(String(ScreenHTML.content[r]))
        }
        let expected = Set(ScreenDisplayConfig.validThemes).subtracting(["auto"])
        XCTAssertEqual(cssIds.subtracting(["light"]), expected, "页面主题与设置侧合法值不同步")
    }

    func testScreenThemeResolutionPriorityAndHysteresis() {
        // 优先级：QA > 手动 > 天气(迟滞) > 场景+时段
        XCTAssertTrue(ScreenHTML.content.contains("var qaTheme"))
        XCTAssertTrue(ScreenHTML.content.contains("window.DECK_THEME_PREF"), "手动主题偏好通道缺失")
        XCTAssertTrue(ScreenHTML.content.contains("pref !== 'auto'"), "auto 必须回落自动解析")
        XCTAssertTrue(ScreenHTML.content.contains("window.DECK_WX_THEME"), "天气族主题通道缺失")
        XCTAssertTrue(ScreenHTML.content.contains("LIGHT_FAMILY[base]"), "天气联动只允许覆盖白天族")
        XCTAssertTrue(ScreenHTML.content.contains("wxThemeChannel.seen >= 2"), "天气族切换必须有迟滞")
        XCTAssertTrue(ScreenHTML.content.contains("if (state.clock < 720) { return 'office-am'; }"),
                      "办公室必须细分上班时段")
        XCTAssertTrue(ScreenHTML.content.contains("if (state.clock < 1020) { return 'office-pm'; }"),
                      "午后到 17:00 前仍是 office-pm")
        XCTAssertTrue(ScreenHTML.content.contains("return 'office-overtime';"),
                      "19:00 之后进入加班主题")
        XCTAssertTrue(ScreenHTML.content.contains("key === lastAppliedTheme"), "重复主题不应反复写 DOM")
    }

    func testOfficeHourlyPalettesAreCompleteAndLegible() throws {
        // 上班时间 10–20 点每小时一套调色板；颜色齐全且 ink/bg 对比度达标。
        let pattern = #"\{ h: (\d+), bg: '#([0-9a-f]{6})', bg2: '#([0-9a-f]{6})', ink: '#([0-9a-f]{6})'"#
        let regex = try NSRegularExpression(pattern: pattern)
        var hours: [Int] = []
        var ratios: [Double] = []
        regex.enumerateMatches(in: ScreenHTML.content, range: NSRange(ScreenHTML.content.startIndex..., in: ScreenHTML.content)) { match, _, _ in
            guard let match,
                  let hRange = Range(match.range(at: 1), in: ScreenHTML.content),
                  let bgRange = Range(match.range(at: 2), in: ScreenHTML.content),
                  let inkRange = Range(match.range(at: 4), in: ScreenHTML.content) else { return }
            hours.append(Int(ScreenHTML.content[hRange]) ?? -1)
            func rgb(_ hex: Substring) -> (Double, Double, Double) {
                var v: UInt64 = 0
                Scanner(string: String(hex)).scanHexInt64(&v)
                return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
            }
            ratios.append(contrast(rgb(ScreenHTML.content[bgRange]), rgb(ScreenHTML.content[inkRange])))
        }
        XCTAssertEqual(hours, Array(10...20), "上班时段应有 10–20 共 11 套每小时调色板")
        for ratio in ratios {
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "每小时调色板对比度不足 (\(ratio))")
        }
    }

    func testOfficeHourlyAppliesOnlyOnAutoMode() {
        XCTAssertTrue(ScreenHTML.content.contains("var OFFICE_HOURLY"))
        XCTAssertTrue(ScreenHTML.content.contains("applyInlinePalette(hourly)"))
        XCTAssertTrue(ScreenHTML.content.contains("clearInlinePalette()"))
        XCTAssertTrue(ScreenHTML.content.contains("capHour"), "缺少 QA 参数 capHour")
        XCTAssertTrue(ScreenHTML.content.contains("theme.indexOf('office') === 0"), "只对办公室场景叠加小时调色板")
        XCTAssertTrue(ScreenHTML.content.contains("!manual && !qaTheme"), "手动锁定与 QA 截图不叠加小时调色板")
    }

    func testHourlySkyColorsAreDefined() {
        // 背景换成「天空渐变 + 太阳光晕」：每小时都有 sky1/sky2/光晕位置，且主题块使用这些令牌。
        XCTAssertTrue(ScreenHTML.content.contains("linear-gradient(180deg, var(--sky-1, var(--bg))"))
        XCTAssertTrue(ScreenHTML.content.contains("radial-gradient(70% 55% at var(--sun-x, 50%) var(--sun-y, 0%)"))
        let skyCount = ScreenHTML.content.components(separatedBy: "sky1: '#").count - 1
        XCTAssertEqual(skyCount, 11, "11 个小时都要有天空色")
        XCTAssertTrue(ScreenHTML.content.contains("'--sky-1': p.sky1"))
        XCTAssertTrue(ScreenHTML.content.contains("'--sun-x': p.sx"))
    }

    func testTimePreviewSpeedChannelExists() {
        // 网页快速预览：?tSpeed=30 即 1 秒 = 30 模拟分钟；只影响胶囊时间，不写 sessionStorage。
        XCTAssertTrue(ScreenHTML.content.contains("var demoSpeed = 0"))
        XCTAssertTrue(ScreenHTML.content.contains("demoOffset = (demoOffset + dt * demoSpeed) % 1440"))
        XCTAssertTrue(ScreenHTML.content.contains("demoSpeed <= 0 && (!lastSave"), "演示模式不得污染时间基准")
    }

    func testCapsuleLensScrubIsPreviewOnly() {
        // 拖动镜片 = 临时看任意时刻：松手回到墙钟，不写 sessionStorage。
        XCTAssertTrue(ScreenHTML.content.contains("var scrubbing = false"))
        XCTAssertTrue(ScreenHTML.content.contains("if (scrubbing && scrubMinute != null) { relNow = scrubMinute; }"))
        XCTAssertTrue(ScreenHTML.content.contains("if (!scrubbing && demoSpeed <= 0"), "拖动期间不得写时间基准")
        XCTAssertTrue(ScreenHTML.content.contains("setPointerCapture"), "拖动需要捕获指针")
        XCTAssertTrue(ScreenHTML.content.contains("scrubMinute = null"), "松手清空预览时间")
    }
}
