# 副屏时间走时自愈（表盘冻结 + 胶囊与墙钟对齐）

## Why

用户实测副屏时间不对：真实 08:42，副屏显示 17:22；手动刷新后显示 08:30 仍不对，而且"刷新一下才行"说明刷新后又会停在某一帧。

两个独立根因：

1. **表盘只靠 rAF 重绘**。`screenTick` 全部挂在 `requestAnimationFrame` 上，窗口被遮挡、显示器休眠、页面被判定隐藏时 rAF 整体停摆，画布就停在最后一帧（停在昨天 17:22；刷新后停在刷新那一刻的 08:30）。
2. **胶囊的时间来自一份跨帧的基准**（`sessionStorage` 里的 `baseT/baseAt`）。基准只在整页重载时写入，正常走时不累积漂移，但只要基准本身在某个时刻被写歪（挂起/唤醒、跨夜回绕、多次重载之间互相覆盖），胶囊就会一直带着这个偏差跑，于是和表盘对不上。

用户要求很明确：**胶囊的时间必须和时钟一致**。

## What Changes

- 表盘加两重兜底：`setInterval(1000)` 无条件补画一次（不依赖 `visibilityState`），并在 `visibilitychange / pageshow / focus / resume` 时强制重拉墙钟后立刻重画。
- 胶囊时间改为**每帧从 `macWall()` 现算**（与表盘同一个来源）：`relNow = relFromWall(wallMinutes())` → `state.t = WDS.tAt(relNow)`，不再把 `baseT + elapsed` 作为时间来源；徽章文案也用同一份墙钟 `WDS.clockText(relNow)`，避免取整差一分钟。
- 胶囊同样加 1s 定时器兜底：rAF 停摆超过 800ms 时用定时器推进并重绘。
- `sessionStorage` 基准只保留"改设置触发整页重载"那几秒的连续性（有效期 90s），过期即丢弃。
- 页面版本 `2026-11-30.6`。

## Capabilities

`remote-web-panel`：副屏走时自愈。

## Impact

- `Panel/Screen/index.html`（`forceWallRefresh`、两个 1s 兜底定时器、胶囊 `advance()` 改为墙钟驱动、`BASE_MAX_AGE`）
- `ScreenHTML.swift`（版本号）
- 测试：`ScreenHTMLTests` +2（`testCapsuleClockIsDerivedFromWallClock`、`testClockRedrawDoesNotDependOnAnimationFrame`）

## 非目标

- 不改胶囊时段/场景/主题逻辑，不改作息配置，不改布局。
- 不引入"屏幕常亮/防休眠"这类系统级手段。
