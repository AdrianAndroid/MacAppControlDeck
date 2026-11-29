# 胶囊圆角档位 + 竖屏排版适配

## Why

时间胶囊只在横屏三栏下调过。把浏览器缩放调成手机竖屏比例后暴露两类问题：

1. 竖屏沿用 flex 百分比高度，胶囊压在月历上、月历格互相叠字，天气卡内容被裁。
2. 胶囊固定为全圆（999px），与有 25px 圆角的时钟/月历/天气卡并排时，两种圆角语言互相打架。

## What Changes

- 新增 `screen.capsule.radius`：`pill`（全圆，默认）/ `card`（与三张卡一致）/ `soft`（小圆角），设置页单选、改动立即生效。
- 卡片圆角抽成 `--card-radius` 令牌，胶囊的 `card` 档直接复用同一令牌，保证"一致"是真一致而不是抄个近似值。
- 竖屏胶囊模式改为四行 grid：时钟 / 天气 / 月历 / 胶囊 各占一行。
- 竖屏收紧天气卡并只保留三天预报，隐藏小时条，把高度让给月历。
- 月历单元格在竖屏收紧，5 行不再叠字。

## Capabilities

`remote-web-panel`：胶囊圆角档位、副屏竖屏排版。

## Impact

- `ScreenCapsuleSettings.swift`（新增 `radius` 字段与 `screen.capsule.radius`；旧响应缺字段时解码回落到 `pill`）
- `ScreenSettingsView.swift`（新增「胶囊圆角」单选行）
- `Panel/Screen/index.html`（`--card-radius`、`data-capsule-radius`、竖屏 grid 与压缩规则），版本 `2026-11-30.4`
- 测试：`ScreenCapsuleSettingsTests` +3、`ScreenHTMLTests` +2

## 非目标

- 不改横屏布局；不改 pets 模式；不引入自由滑块（仍是三档预设）。
