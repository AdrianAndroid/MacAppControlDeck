# Tasks

- [x] 引入 `deckClock` 单一时间源 + 统一心跳（`setInterval(tick, 250)`，秒变化才通知）
- [x] 表盘重绘、胶囊兜底改订阅 `deckClock.onSecond`
- [x] 月历（今天判断 / 网格 / 换月 / 跨日 / 星期几）改读统一时间源，网格改 UTC
- [x] 倒计时（剩余、里程碑、每秒调度、宠物剩余分钟）改读 `deckClock.epoch()/ms()`
- [x] 天气时间与日期标签改用 `deckClock.wallOf()/now()`
- [x] 宠物调度、事件轮询、页面重载时间戳统一
- [x] 版本升到 `2026-11-30.8`，构建、覆盖安装
- [x] 验证：禁用 rAF 后截图，表盘 / 胶囊徽章 / 天气署名同为 08:56；790×335 与 1280×673 排版无回归
- [x] 测试：`swift test --filter Screen` 53 项全绿
- [x] 归档并同步 `openspec/specs/remote-web-panel/spec.md`
