# app-control（delta）

## ADDED Requirements

### Requirement: 连续激活最新优先

激活流水线 SHALL 只保留最新一次请求：新请求开始时，仍在执行中的旧请求 MUST 在下一个检查点停止后续策略并返回 `superseded`，不得把前台从新请求已切到的应用抢回去。

#### Scenario: 连点两个不同按钮

- **WHEN** 用户在 1 秒内先后点击 A、B 两个应用
- **THEN** A 的流水线在下一个检查点退出，B 完成激活并保持前台
- **AND** 页面/菜单不弹「A 未完成」之类的失败提示

#### Scenario: 慢应用兜底

- **WHEN** 先点的应用在 Dock 点击后 2 秒内没有成为前台，用户已点另一个应用
- **THEN** 旧请求不再继续 AXRaise / LSOpen 兜底

#### Scenario: 单次点击不受影响

- **WHEN** 只点击一次
- **THEN** 行为与升级前一致，结果状态照常返回
