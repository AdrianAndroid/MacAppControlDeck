## 1. OpenSpec

- [x] 1.1 建立 `add-screen-sky-gradient` 变更与 `remote-web-panel` delta

## 2. 实现

- [x] 2.1 背景改为天空渐变 + 太阳光晕两层
- [x] 2.2 12 套命名主题补 `--sky-1/--sky-2/--sun-glow/--sun-x/--sun-y`
- [x] 2.3 11 套小时调色板补天空与光晕，内联写入/清除；页面版本 2026-11-30.13

## 3. 验证

- [x] 3.1 `swift test --filter ScreenHTMLTests` 29 项全绿（含天空令牌与 11 小时天空色）
- [x] 3.2 重抓 12 + 11 张截图，两块原型板更新
- [x] 3.3 真机：内联 `--sky-1=#c6b3ab`、`--sun-glow=rgba(214,132,94,.24)` 为 20 点暮色

## 4. 收尾

- [x] 4.1 同步规格与 README
- [x] 4.2 归档
