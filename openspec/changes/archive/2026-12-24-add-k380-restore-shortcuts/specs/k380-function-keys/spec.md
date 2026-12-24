## MODIFIED Requirements

### Requirement: K380 结果提示与截图兼容
K380 恢复命令 SHALL 点击即执行，并以自动消失的非模态 Toast 显示结果，无需确认。

#### Scenario: 提示显示时触发截图
- **WHEN** K380 结果提示显示时，用户按已启用的截图快捷键
- **THEN** 提示不会阻塞截图流程，截图可包含当时显示的提示窗口

## ADDED Requirements

### Requirement: K380 快捷入口
控制台 SHALL 提供默认可见的独立状态栏按钮，以及可取消置顶的默认下拉菜单命令，两者均执行同一恢复操作。

#### Scenario: 使用快捷入口
- **WHEN** 用户点击独立键盘按钮或置顶的恢复命令
- **THEN** 控制台立即执行恢复操作并显示结果

#### Scenario: 管理快捷入口
- **WHEN** 用户隐藏独立按钮或取消置顶
- **THEN** 对应入口消失，且应用重启后保留该选择
