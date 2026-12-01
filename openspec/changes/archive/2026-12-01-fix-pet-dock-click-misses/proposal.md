# 修复：桌宠快捷栏点击偶发无反应

## Why

用户反馈快捷栏图标「有时候点上去一点儿反应都没有」。两个原因叠加：

1. 点击命中依赖整条胶囊上的 `DragGesture(minimumDistance: 0)`，任何重建或位移打断手势，`onEnded` 就不会触发；
2. `updatePetFrame` 在桌宠拖动 / 缩放 / 屏幕切换时频繁调用，而 `relayout` 每次都重建 SwiftUI 根视图（`hosting.rootView = ...`），恰好把进行中的点击手势打断。

## What Changes

- 点击改由每个图标自己的 `onTapGesture` 处理（刷新格同理），不再依赖整条手势的坐标换算。
- 整条手势只负责「单行模式横向拖动滚动」，且最小拖动距离 3pt；换行模式不挂整条手势。
- `PetDockCenter` 缓存已构建的尺寸/宽度，只在尺寸或桌宠宽度真正变化时重建根视图；桌宠移动只更新窗口 frame。
- 保持悬停气泡、右键菜单、换行/单行布局不变。

## Capabilities

- `desktop-pet`：快捷栏点击可靠性。

## Impact

- 代码：`Pet/PetDockView.swift`（图标级点击、手势收敛）、`Pet/PetDock.swift`（`syncRootView` 条件重建）。
- 测试：PetDockLayout/Source/Tooltip 现有 25 项回归。
- 不改变：排序、统计、来源切换、右键菜单、布局算法。

## 非目标

- 不改 `DeckState.perform` 的激活流水线。
- 不做双击/长按等新手势。

## 无新增用户可见入口说明

纯交互修复，按 R0 不需要新增内置操作。
