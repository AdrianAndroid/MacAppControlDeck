# 副屏主题体系：场景 + 时段 + 天气 + 手动覆盖

## Why

时间胶囊只有 light / dusk / dark 三套主题，白天（公寓晨光、早高峰地铁、办公室日光三个场景）共用同一套米白令牌，一坐一下午颜色毫无变化，用户反馈单调。白天需要更细的主题区分，同时不能破坏现有三张卡（时钟 / 月历 / 天气）的可读性与已修好的天气图标着色。

## What Changes

- 页面主题从 3 套扩到 9 套（新增 6 套浅色 + 保留 dusk / dark）：
  `morning`（晨光暖米，等同现 light）、`metro`（地铁冷青）、`office-am`（办公上午冷白）、`office-pm`（办公午后暖灰）、`rain`（雨天青灰）、`snow`（雪天冷白）、`mist`（雾天灰白）、`dusk`、`dark`；旧 `light` 令牌块保留为兜底别名。
- 主题解析优先级：QA 参数（`?capTheme=`，仅走查）> 手动选择 > 天气联动 > 场景 + 时段：
  - 场景 + 时段：公寓晨光 → morning；早高峰地铁 → metro；办公室按 14:00 分界切 office-am / office-pm；晚高峰地铁 → dusk；跨夜 → dark。
  - 天气联动：天气族为雨/雷 → rain、雪 → snow、雾/霾 → mist，只在白天族主题上生效（夜间下雨仍保持夜晚）；天气族切换需连续两次轮询一致（迟滞），天气关闭时回退场景主题，加载失败保持上次。
  - 手动选择：设置 → 副屏 → 外观 新增「页面主题」：跟随自动（默认）+ 9 套主题；选了就整页锁定，经 `/api/screen/display` 下发，设置变更由既有事件推送触发副屏重载。
- 像素街景引擎不动：引擎内部仍只认 light / dusk / dark 三档色调画房间，主题细分只在页面令牌层。
- 每套新主题必须配齐全套令牌（底色、文字、叠层、卡片、边框、`--wx-asset-filter` 等），并加两类回归测试：
  - 令牌齐全 + 浅色主题关闭图标反相；
  - ink 与背景的 WCAG 对比度 ≥ 4.5，防止再次出现「看不见」。

## Capabilities

- `remote-web-panel`：副屏主题体系（场景 / 时段 / 天气 / 手动覆盖）。

## Impact

- 代码：`Panel/Screen/index.html`（主题令牌块 + `applyTheme` 重写）、`Panel/ScreenHTML.swift`（版本）、`Modules/RemoteControl/ScreenDisplaySettings.swift`（theme 字段）、`UI/ScreenSettingsView.swift`（主题选择器）、`Server/APIRouter.swift` 不变（config 自动带上新字段）。
- 测试：`ScreenHTMLTests`（令牌齐全 / 对比度 / 优先级标记 / 主题清单与设置侧同步）、`ScreenDisplaySettingsTests`（默认、持久化、非法值归一）。
- 不改变：三张卡布局、像素街景画法、天气数据链路、配对与安全边界。

## 非目标

- 不新增像素街景场景（新房间另开变更）。
- 不做主题随时间平滑渐变（切换为整页换肤，不做动画插值）。
- 不在副屏页面上放主题按钮（仍由 Mac 端统一下发）。

## 无新增用户可见入口说明

主题选择器位于已有「设置 → 副屏」内，属设置项不新增独立打开按钮；按 R0 无需内置操作。
