## 1. OpenSpec

- [x] 1.1 建立 `add-office-hourly-palette` 变更与 `remote-web-panel` delta

## 2. 实现

- [x] 2.1 `OFFICE_HOURLY` 11 套调色板 + 内联变量应用/清理
- [x] 2.2 自动模式办公室场景按小时叠加；手动/天气/QA 不叠加
- [x] 2.3 QA `?capHour=`、页面版本 2026-11-30.12

## 3. 验证

- [x] 3.1 `swift test --filter ScreenHTMLTests`：调色板齐全 + 对比度 + 叠加条件标记
- [x] 3.2 抓 10–20 点 11 张截图，生成每小时原型板与时间轴回放（15 段）
- [x] 3.3 真机：线上页面 data-theme=office-overtime、内联 `--bg` 为对应小时值

## 4. 收尾

- [x] 4.1 同步规格、README、原型板
- [x] 4.2 归档
