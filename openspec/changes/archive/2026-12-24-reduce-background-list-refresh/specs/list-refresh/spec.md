## ADDED Requirements

### Requirement: 列表刷新
桌宠 SHALL 在显示时、切换来源时以及用户点击后一秒刷新运行列表，且不定时枚举。设备与副屏列表 SHALL 仅在内容变化时通知界面。

#### Scenario: 连续点击
- **WHEN** 用户连续点击快捷栏刷新、应用或退出操作
- **THEN** 合并待执行刷新，在最后一次点击后一秒读取列表
