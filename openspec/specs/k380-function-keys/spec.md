# K380 功能键

## Purpose

通过控制台一次性恢复已连接 K380 的标准功能键。

## Requirements

### Requirement: Restore standard function keys
控制台 SHALL 提供一次性操作来恢复已连接 K380 的标准 F1～F12 模式。

#### Scenario: Trigger the shortcut
- **WHEN** 用户点击恢复操作
- **THEN** 控制台 SHALL 调用随应用提供的对应架构工具并显示结果

#### Scenario: Manage K380 alongside other modules
- **WHEN** 用户查看模块管理、设置侧栏或菜单栏
- **THEN** 控制台 SHALL 提供 K380 独立开关、设置页和模块子菜单，并可从子菜单直接恢复功能键。
