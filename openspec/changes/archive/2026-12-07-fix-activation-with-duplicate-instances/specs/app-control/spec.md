# app-control（delta）

## ADDED Requirements

### Requirement: 同 bundleID 多实例与无窗口应用的激活

当同一 `bundleID` 存在多个进程（例如 Chrome 的旧实例与 helper 进程）时，激活流水线 SHALL 选择「真正在用的实例」：前台实例优先，其次选择拥有 AX 窗口的实例，再次选择 `regular` 策略实例，最后才取第一个。激活成功判定 SHALL 在已授权辅助功能时额外要求 `regular` 应用至少存在一个未最小化的 AX 窗口；不满足时 MUST 继续执行后续策略，而不是直接报成功。`regular` 应用一个窗口都没有时，流水线 SHALL 发送一次 LSOpen（等价 `open -a`）以触发 `applicationShouldHandleReopen` 让应用重开窗口。

#### Scenario: 多个实例只有一个有窗口

- **WHEN** 同 bundleID 下有 0 窗口与有窗口两类实例，用户点击应用按钮
- **THEN** 激活与 AXRaise 落在有窗口的实例上，窗口来到前台
- **AND** 诊断日志的窗口数统计该 bundleID 全部实例

#### Scenario: 窗口被最小化

- **WHEN** 目标应用已在前台但窗口被最小化
- **THEN** 不直接判定成功，继续执行 AXRaise 取消最小化并置于前台

#### Scenario: 一个窗口都没有

- **WHEN** 目标 regular 应用在跑但没有任何窗口
- **THEN** 流水线发送 LSOpen reopen，让应用自己新建窗口
- **AND** 若仍然没有窗口，反馈「已切到前台，但这个应用当前没有任何窗口」，不谎报成功

#### Scenario: 未授权辅助功能

- **WHEN** 未授权辅助功能
- **THEN** 成功判定退回「目标成为前台」的旧行为，不因读不到 AX 窗口误报失败
