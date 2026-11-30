## 1. OpenSpec

- [x] 1.1 建立 `fix-screen-weather-hero-theme-color` 变更与 `remote-web-panel` 能力 delta

## 2. 实现

- [x] 2.1 新增 `--wx-asset-filter` 令牌：默认 `invert(1)`，浅色主题 `none`
- [x] 2.2 `svg.wx-asset` 改用该令牌，去掉写死的 `invert(1)`
- [x] 2.3 页面版本升到 `2026-11-30.9`，已打开页面自动整页重载

## 3. 验证

- [x] 3.1 `swift test --filter ScreenHTMLTests`：21 项全绿（含新增主题着色断言）
- [ ] 3.2 真机：白天场景副屏天气主图标为深色可见；切黄昏/夜晚场景变白（留给人工验收）

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/remote-web-panel/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-11-30-fix-screen-weather-hero-theme-color/`
