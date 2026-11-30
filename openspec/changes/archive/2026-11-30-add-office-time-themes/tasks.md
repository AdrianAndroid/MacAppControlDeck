## 1. OpenSpec

- [x] 1.1 建立 `add-office-time-themes` 变更与 `remote-web-panel` delta

## 2. 实现

- [x] 2.1 新增 office-noon / office-golden / office-overtime 令牌块
- [x] 2.2 场景映射按 720 / 840 / 1020 / 1140 分五段
- [x] 2.3 设置侧合法值与中文名、页面版本 2026-11-30.11

## 3. 验证

- [x] 3.1 `swift test --filter ScreenHTMLTests/ScreenDisplaySettingsTests`：33 项全绿（覆盖 12 套令牌/对比度/反相/映射）
- [x] 3.2 构建安装重启，`?capTheme=` 抓取三套新主题截图，线上 `/screen/` 已是 .11
- [ ] 3.3 真机：19:00 后自动进入加班暖灰（由时间驱动，人工观察）

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/remote-web-panel/spec.md`、README、原型板与时间轴回放
- [x] 4.2 归档
