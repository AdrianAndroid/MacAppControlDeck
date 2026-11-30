# 提案：桌宠快捷栏增加「当前运行的应用」来源

## Why

桌宠底部快捷栏目前只有一种数据源：手机 Deck 里预先配置的「应用」按钮。想直接切到正在用、但没配过按钮的应用，必须先去设置里加一条按钮；反过来，已经关掉的应用仍占着栏位。用户希望快捷栏能直接反映「现在开着什么」，同时保留现有按配置展示的方式。

## What Changes

- 设置 → 桌面宠物 → 底部快捷栏新增「图标来源」二选一：
  - `手机 Deck 应用`（默认，行为与现状完全一致）
  - `当前运行的应用`
- 「当前运行的应用」的取数范围：`activationPolicy == .regular`（有 Dock 图标）、未终止、有 bundleID 的应用，包含 Finder；排除菜单栏后台程序（LSUIElement）、系统服务与本程序自身。
- 运行来源下图标来自进程 `bundleURL`，点击仍按 bundleID 激活，不新增系统权限。
- 排序、冷却、半衰期、5 秒防抖全部复用共享的 `AppDockOrdering`，不新增排序模式或公式：
  - 点击频率 / 最近使用：有点击记录的按原规则；无记录的兜底为「Deck 已配置的按配置顺序在前，其余按启动时间正序」。
  - 手动顺序：运行来源下不支持拖动，等同上述兜底顺序。
- 点击统计与手机面板共用同一份；运行来源下点击未配置的应用也会记权重。
- 运行集合变化 3 秒内同步：条宽按图标数重算并相对桌宠窗口居中；可显示应用为 0 时隐藏整条。
- 运行来源下不显示绿色运行圆点（所有图标本就在运行）；切回 Deck 来源恢复现有开关行为。
- 悬停气泡、拖动滚动、「最近点击」变浅、快捷打开入口均不变。

**非目标**：

- 不给手机面板增加来源切换，手机继续只展示 Deck 配置的应用按钮。
- 不为运行列表做手动拖拽或独立持久顺序。
- 不新增排序模式、不改冷却 / 半衰期公式与默认值。
- 不新增 `pet.open` 之外的快捷打开按钮（模块已有入口，按 R0 豁免）。
- 不监控后台进程的实时启停（仍按现有 3 秒轮询节奏）。

## Capabilities

### Modified Capabilities

- `desktop-pet`：快捷栏新增可切换的图标来源，运行来源下的取数范围、排序兜底与显隐规则。

## Impact

- 代码：
  - `Modules/Pet/PetDockSource.swift`（新）：来源枚举、运行中应用快照与组装规则。
  - `Modules/Pet/PetDock.swift`：`PetDockSettings` 新增 `source`；`PetDockCenter` 按来源计算条宽与显隐。
  - `Modules/Pet/PetDockView.swift`：按来源取列表、隐藏运行圆点、点击时传入当前顺序。
  - `Modules/Pet/PetSettingsView.swift`：来源选择器、动态数量文案、手动模式说明。
  - `Modules/AppDock/AppDockOrdering.swift`：`recordClick` 支持传入当前顺序用于冻结快照。
- 数据：新增 UserDefaults 键 `pet.dock.source`，默认 `deckApps`；升级后行为不变，无需迁移。
- 权限：无新增；读取运行中应用列表与系统 Dock 一致，不需要辅助功能 / 输入监控 / 屏幕录制。
- 测试：新增运行来源组装与筛选用例，补 `recordClick` 冻结快照用例，回归 `--filter Pet` 与 `AppDockOrderingTests`。
