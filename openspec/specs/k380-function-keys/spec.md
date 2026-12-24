# K380 功能键

## Purpose

约定控制台如何一次性恢复已连接 K380 的标准功能键，以及如何显示恢复结果，让用户在结果提示出现时仍可使用截图快捷键。

## Requirements

### Requirement: Restore standard function keys
控制台 SHALL 提供一次性操作来恢复已连接 K380 的标准 F1～F12 模式。

#### Scenario: Trigger the shortcut
- **WHEN** 用户点击恢复操作
- **THEN** 控制台 SHALL 调用随应用提供的对应架构工具并显示结果

#### Scenario: Manage K380 alongside other modules
- **WHEN** 用户查看模块管理、设置侧栏或菜单栏
- **THEN** 控制台 SHALL 提供 K380 独立开关、设置页和模块子菜单，并可从子菜单直接恢复功能键。

### Requirement: K380 结果提示与截图兼容
K380 恢复命令 SHALL 点击即执行，并以自动消失的非模态 Toast 显示结果，无需确认。

#### Scenario: 提示显示时触发截图
- **WHEN** K380 结果提示显示时，用户按已启用的截图快捷键
- **THEN** 提示不会阻塞截图流程，截图可包含当时显示的提示窗口

### Requirement: K380 快捷入口
控制台 SHALL 提供默认可见的独立状态栏按钮，以及可取消置顶的默认下拉菜单命令，两者均执行同一恢复操作。

#### Scenario: 使用快捷入口
- **WHEN** 用户点击独立键盘按钮或置顶的恢复命令
- **THEN** 控制台立即执行恢复操作并显示结果

#### Scenario: 管理快捷入口
- **WHEN** 用户隐藏独立按钮或取消置顶
- **THEN** 对应入口消失，且应用重启后保留该选择

### Requirement: Fn 按钮图标
K380 快捷入口 SHALL 使用上方内含 K380、中间内含 Fn 文字的圆角方框图标。

#### Scenario: 显示恢复入口
- **WHEN** 状态栏或置顶菜单显示 K380 恢复入口
- **THEN** 入口图标显示圆角方框，上方为小号 K380，中间为较大的 Fn
