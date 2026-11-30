# Tasks

- [x] 表盘：`setInterval(1000)` 无条件补画，回前台/唤醒/重新激活时 `forceWallRefresh`
- [x] 胶囊：`advance()` 改为每帧由 `macWall()` 推导 `t`，徽章文案同源
- [x] 胶囊：rAF 停摆 800ms 以上的 1s 定时器兜底
- [x] `sessionStorage` 基准加 90s 有效期
- [x] 页面版本升到 `2026-11-30.6`，覆盖安装并核对 `/api/time`
- [x] 验证：杀掉 rAF 后截图，表盘与胶囊徽章仍与真实时间一致（08:48 / 08:48）
- [x] 测试：`swift test --filter Screen` 51 项全绿
- [x] 归档并同步 `openspec/specs/remote-web-panel/spec.md`
