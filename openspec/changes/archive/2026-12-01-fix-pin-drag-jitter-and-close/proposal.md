# 修复：钉图拖动哆嗦、右上角关闭按钮不生效

## Why

上一版把拖动改成手动后出现两个问题：

1. **哆嗦**：用 `event.locationInWindow` 算位移，窗口一动，鼠标相对窗口的坐标也跟着变，形成自激反馈；同时 `isMovableByWindowBackground` 还开着，系统后台拖动也在改坐标，两个来源叠加。
2. **关闭按钮不生效**：控件区命中判断按「y 从下往上」写死，但 `NSHostingView` 是 flipped（y 从上往下），右上角判定实际落到了底部，点关闭按钮被当成拖窗口。

## What Changes

- 拖动锚点改用屏幕坐标 `NSEvent.mouseLocation`，窗口位移不再自激。
- 关闭 `window.isMovableByWindowBackground`，只保留一套手动拖动。
- 控件区判断按 `isFlipped` 区分方向：右上角 96×92 内不拖窗口，把事件交给 SwiftUI 按钮。

## Capabilities

- `capture-overlay-parity`：钉图拖动稳定性与按钮命中。

## Impact

- 代码：`MacShotKit/LegacyPinWindowController.swift`。
- 不改变：钉图尺寸、级联位置、Esc 关闭、缩放与右键菜单。

## 非目标

- 不改编辑/保存流程。

## 无新增用户可见入口说明

纯交互修复，按 R0 不需要内置操作。
