# host-app-shell 变更（fix-settings-window-pops-on-launch）

## ADDED Requirements

### Requirement: 启动不自动弹出窗口

应用 SHALL 以菜单栏驻留方式启动，启动过程 SHALL 不创建或显示任何应用窗口；设置窗口只允许在用户主动操作（菜单栏「设置…」、⌘,、`macappcontroldeck://settings/...` 深链接）时出现。

#### Scenario: 冷启动

- **WHEN** 用户启动或重启 MacAppControlDeck
- **THEN** 只出现菜单栏状态图标，不出现设置窗口或其他普通窗口
- **AND** 上次退出时是否打开过设置窗口不影响本次启动

#### Scenario: 主动打开设置

- **WHEN** 用户点击菜单栏「设置…」、按 ⌘,，或打开设置深链接
- **THEN** 设置窗口正常出现并激活
- **AND** 深链接指定的标签页（如桌面宠物）被选中

#### Scenario: 设置窗口聚焦时的常用快捷键

- **WHEN** 设置窗口是当前活动窗口
- **THEN** ⌘, 再次前置设置窗口，⌘Q 退出应用
