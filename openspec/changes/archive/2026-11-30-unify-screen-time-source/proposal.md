# 副屏统一时间源（一套系统一套时钟）

## Why

副屏上至少有五套各自取时的写法：表盘/胶囊读 `macWall()`，月历用本机时区的 `new Date(viewYear, viewMonth, 1)`，倒计时拿 `Date.now()/1000` 去减服务端给的 `targetEpoch`，宠物用 `Date.now()` 做调度，天气时间自己手工加 `macOffsetMinutes`。同一块屏上出现多个「现在」的定义，只要设备时钟/时区、页面挂起、跨夜回绕中有一处不同步，就会表现为"两个时间不一致"，且排查时无法判断哪个可信。

用户要求：整个副屏的所有时间机制用同一个——毕竟是一套系统。

## What Changes

- 新增单一时间源 `deckClock`（`window.deckClock`）：内部只有 `macWall()` 一份实现（服务端 epoch + 本机流逝，UTC 字段即 Mac 本地墙钟），对外提供 `now / ms / epoch / wallOf / wallMinutes / wallSeconds / dayKey / onSecond / tick`。
- 统一心跳：`setInterval(tick, 250)` 只在秒变化时通知订阅者；表盘重绘与胶囊兜底都改成 `deckClock.onSecond(...)`，不再各自开 1s 定时器。
- 全部取时点改走 `deckClock`：表盘重绘、月历（`isToday` / 渲染 / 换月 / 回今天 / 跨日检测 / 星期几）、倒计时（剩余时间、里程碑、每秒调度、宠物"快下班"）、宠物调度、天气时间与「今天/明天/后天/周几」、页面重载与事件轮询时间戳、胶囊（`macNow/wallMinutes` 直接委托）。
- 月历格改按 UTC 计算（`Date.UTC(viewYear, viewMonth, 1)`），与墙钟 UTC 字段同口径，跨时区不会再错一格。
- 页面版本 `2026-11-30.8`。

## Capabilities

`remote-web-panel`：副屏统一时间源。

## Impact

- `Panel/Screen/index.html`（新增 `deckClock`；表盘/月历/倒计时/宠物/天气/胶囊/轮询全部改为读它；月历 UTC 化）
- `ScreenHTML.swift`（版本号）
- 测试：`ScreenHTMLTests` +1（`testAllScreenClocksShareOneTimeSource`），并更新 `testClockRedrawDoesNotDependOnAnimationFrame` 到统一心跳写法

## 非目标

- 不改任何视觉排版与交互；不引入时区设置项；不改服务端 `/api/time` 口径。
