# 修复：连续点多个按钮时最新一次不生效

## Why

连点不同按钮时，每次点击都会各自跑一遍「Dock AXPress → AXRaise → activate(from:) → LSOpen」流水线，每一步最多等 2 秒。先点的那个可能在几秒后才执行到兜底策略，把前台从「后点、已经切过去的应用」又抢回去；用户看到的就是「点了好几个，最新那个没反应」。

## What Changes

- 新增 `ActivationGate`（线程安全令牌）：每次激活请求取一个递增 token，新请求让旧请求立即过期。
- `AppControl.activate` 把 token 传进整条流水线：启动等待循环、每个策略的判定前后都会检查是否过期；过期即返回 `.superseded` 并停止后续策略，不再抢前台。
- `ActivateStatus` 新增 `superseded`；`QuickActionRunner` 把它当成功处理（不弹失败提示），手机接口如实返回 `superseded` 状态。
- 单测覆盖令牌语义（只有最新 token 有效、并发下唯一）。

## Capabilities

- `app-control`：连续激活时的最新优先语义。

## Impact

- 代码：`Control/AppControl.swift`、`Model/Models.swift`、`Control/QuickActionRunner.swift`。
- 测试：新增 `ActivationGateTests`；既有激活用例不受影响（R3 默认跳过）。
- 行为：单次点击不变；连点只执行最新的，旧点击静默作废。

## 非目标

- 不做「排队执行全部点击」。
- 不改 Dock AXPress / AXRaise 策略本身。

## 无新增用户可见入口说明

纯行为修复，按 R0 不需要新增内置操作。
