# 副屏天气主图标随主题着色

## Why

副屏天气卡左上角的主天气图标用 Meteocons Monochrome 动画 SVG，素材线稿固定为黑色；页面用一条写死的 `filter: invert(1)` 把它反相成白色，适配深色底。v0.4.3 引入时间胶囊的三态主题后，白天场景会把页面切到浅色主题（`--ink` 变成深色），但这条 filter 没跟着变，白色图标落在米白背景上几乎看不见。

## What Changes

- 把反相滤镜改为主题变量 `--wx-asset-filter`：深色（默认）/ 黄昏 / 深色主题为 `invert(1)`，浅色主题为 `none`。
- 主天气图标因此跟随主题：浅色底是深色线稿，深色底是白色线稿；静态版（减少动态）仍用 `currentColor`，不受影响。
- 副屏页面版本升到 `2026-11-30.9`，触发已打开页面的整页重载。
- 回归测试：断言 CSS 不再写死 `invert(1)`，且浅色主题块内关闭反相。

## Capabilities

- `remote-web-panel`：副屏天气主图标的主题着色。

## Impact

- 代码：`Panel/Screen/index.html`（主题令牌 + 一条 CSS 规则）、`Panel/ScreenHTML.swift`（页面版本）。
- 测试：`ScreenHTMLTests.testWeatherHeroAssetFollowsTheme`。
- 不改变：图标映射、动画、减少动态逻辑、小图标与天气布局。

## 非目标

- 不重做 Meteocons 素材（不改 SVG 内的 `black` / `white` 写死颜色）。
- 不调整浅色主题的其它配色。

## 无新增用户可见入口说明

纯视觉修复，无新增窗口或功能入口，按 R0 不需要内置操作。
