# 桌宠快捷栏性能优化

## Why

点击丢事件的根因之一是每次桌宠位移都重建根视图；顺着这条线看，快捷栏还有几处明显的重复开销：

- 3 秒轮询里 `NSWorkspace.runningApplications` 被枚举 3 次（中心 Timer、视图 Timer、清理最近点击各一次）；
- 每次重绘（包括鼠标 hover）都重新排序（分数要遍历点击历史并算 `pow`）；
- 每个图标每次重绘都调 `NSWorkspace.icon(forFile:)` 查 LaunchServices；
- 桌宠移动时无条件 `setFrame` + `orderFrontRegardless` + 隐藏气泡。

## What Changes

- 删除 `PetDockCenter` 里那份 3 秒 Timer，只保留视图 Timer + 系统启停通知；一次枚举同时喂给运行列表与「最近点击」清理。
- 排序结果按「来源 + 排序 revision + 应用 id 列表」缓存，悬停/动画重绘不再排序。
- 新增 `PetDockIconCache`：按 appPath / 符号缓存 NSImage，图标只查一次。
- `updatePetFrame` 位置未变直接返回；窗口只改尺寸时 `setFrame`，纯位移用 `setFrameOrigin`，已可见时不再 `orderFrontRegardless`；位置没变不隐藏气泡。
- 根视图只在尺寸/宽度变化时重建（上一提交已引入 `syncRootView`，本次补齐位置更新路径）。

## Capabilities

- `desktop-pet`：快捷栏渲染与轮询开销。

## Impact

- 代码：`Pet/PetDock.swift`（去重复 Timer、窗口更新）、`Pet/PetDockView.swift`（排序/图标缓存、单次枚举）、`Pet/PetDockSource.swift`（快照重载 + 图标缓存）。
- 测试：PetDockLayout/Source/Tooltip/Settings 31 项回归。
- 行为不变：点击、右键菜单、悬停气泡、换行/单行、运行来源刷新时机（通知即时 + 3 秒兜底）。

## 非目标

- 不改像素渲染与动画帧率。
- 不做增量 diff 渲染，仍是 SwiftUI 常规重绘。

## 无新增用户可见入口说明

纯性能改动，按 R0 不需要新增内置操作。
