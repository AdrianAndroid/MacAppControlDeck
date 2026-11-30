# desktop-pet（delta）

## ADDED Requirements

### Requirement: 快捷栏右键退出应用

桌宠快捷栏的应用图标 SHALL 在右键时弹出上下文菜单，菜单 SHALL 至少包含「退出应用」与「强制退出」两个动作；刷新格与空白区域 MUST NOT 弹菜单。退出动作 MUST 只作用于对应 bundleID 的进程，不修改已保存的按钮配置。

#### Scenario: 右键菜单

- **WHEN** 在某个应用图标上右键
- **THEN** 弹出菜单：应用名、分隔线、「退出应用」、「强制退出」
- **AND** 左键点击行为、悬停气泡与拖动滚动不受影响

#### Scenario: 退出应用

- **WHEN** 选择「退出应用」
- **THEN** 对该 bundleID 的运行中进程调用 `terminate()`，等同用户正常退出
- **AND** 运行来源下该应用随即从快捷栏消失，Deck 按钮配置不变

#### Scenario: 强制退出

- **WHEN** 应用无响应，选择「强制退出」
- **THEN** 对该进程调用 `forceTerminate()`

#### Scenario: 没有可退出的进程

- **WHEN** 该 bundleID 当前没有运行中的进程（图标来自已保存的 Deck 按钮）
- **THEN** 菜单仍可用，执行退出时静默返回，不弹错误框、不崩溃

#### Scenario: 刷新格

- **WHEN** 在运行来源的刷新格上右键
- **THEN** 不弹出退出菜单
