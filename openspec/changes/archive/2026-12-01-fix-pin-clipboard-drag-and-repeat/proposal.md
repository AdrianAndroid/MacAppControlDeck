# 修复：钉剪贴板弹窗拖不动、再次钉不住

## Why

「钉剪贴板内容」生成的钉图窗口是 borderless + nonactivating 面板，SwiftUI 的 `NSHostingView` 把 `mouseDown` 吃了，`isMovableByWindowBackground` 不生效，整张钉图拖不动。第二个问题：重复钉图时新面板没有明确抬到最上，容易被上一张完全盖住，看起来像「再次点击没反应」。

## What Changes

- `PinHostingView` 手动实现拖动：在非控件区域按下时记录鼠标与窗口原点，`mouseDragged` 里按位移 `setFrameOrigin`；右上角 96×92 的「编辑/关闭/百分比」区域不参与拖动，避免和按钮抢事件。
- 重复钉图时对新面板执行 `makeKeyAndOrderFront` + `orderFrontRegardless`，保证后钉的图始终在最上层。
- 测试钩子：`ClipboardPinService.pinCount / lastPinWindow / closeAllPins / pinForTesting`，用于回归。
- 新增 `PinRepeatTests`：连续钉两张得到两个窗口、钉图窗口为 nonactivating、尺寸有效。

## Capabilities

- `capture-overlay-parity`：钉图窗口的拖动与重复钉图。

## Impact

- 代码：`MacShotKit/LegacyPinWindowController.swift`、`MacShotKit/ClipboardPinService.swift`。
- 测试：新增 `PinRepeatTests` 2 例；既有 `PinPlacementTests` 不变。
- 不改变：钉图缩放/滚轮、右键菜单、Esc 关闭、贴图位置逻辑。

## 非目标

- 不做钉图多选/对齐/吸附。
- 不改编辑与保存路径。

## 无新增用户可见入口说明

纯交互修复，按 R0 不需要新增内置操作。
