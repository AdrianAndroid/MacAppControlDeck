# 修复：仅快捷栏模式手柄拖动不跟随鼠标

## Why

手柄最初画在快捷栏同一个 SwiftUI 视图里，用 `DragGesture` 的 `translation` 移动窗口。窗口一移动，手势坐标系跟着动，位移被自我抵消；鼠标一离开手柄区域，手势直接被取消 —— 表现就是「按住拖，几乎不动 / 完全不跟手」。

尝试过 `NSViewRepresentable` + `performDrag`，但 SwiftUI hosting 层没有把点击路由到背景里的 NSView，也没有解決移动中的事件丢失。

## What Changes

- 手柄改成**独立的小 NSPanel**（22×22，纯 AppKit 绘制四向箭头），贴在快捷栏左上角外侧 6pt。
- 拖动时只移动快捷栏主面板；手柄窗口自身只做跟随定位，拖动过程中光标始终在同一个窗口里，`mouseDragged` 不会丢。
- 位移用屏幕坐标 `NSEvent.mouseLocation` 相对按下时的位置计算，1:1 跟手；松手把窗口原点归一化写入 `pet.dockOnly.anchor.<screenID>`。
- 手柄随快捷栏一起夹在屏幕可见区内；顶部放不下时翻到快捷栏下沿左侧。
- `hitTest` 强制命中手柄视图、`openHand` 光标、hover 变亮沿用。

## Capabilities

- `desktop-pet`：仅栏模式手柄拖动。

## Impact

- 代码：`Pet/PetDock.swift`（`PetDockHandlePanel` + 拖动逻辑）、`Pet/PetDockView.swift`（移除 SwiftUI 手柄）。
- 行为：手柄视觉与位置不变，拖动从此 1:1 跟手。
- 不改变：快捷栏布局、点击、右键、锚点持久化语义。

## 非目标

- 不做双击复位、多屏手柄跟随（手柄按主屏定位）。

## 无新增用户可见入口说明

交互修复，按 R0 不需要内置操作。
