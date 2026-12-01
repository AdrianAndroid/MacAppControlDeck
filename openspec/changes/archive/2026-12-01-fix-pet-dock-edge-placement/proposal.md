# 修复：桌宠贴屏幕边时快捷栏最外一格点不到

## Why

快捷栏固定贴在桌宠下方、水平居中，没有做屏幕边界处理：桌宠移到屏幕底部时整条栏会落到屏幕外；贴左右边时最外一列贴着屏幕边缘，用户反馈点不动，必须先把桌宠挪离边缘。

## What Changes

- 新增 `PetDockPlacement.origin`：先试「桌宠下方」，下方放不下（`minY` 不足）就翻到桌宠上方；水平、垂直都夹进屏幕 `visibleFrame`，四边留 4pt 内缩。
- `PetDockCenter.relayout` 用桌宠中心所在屏幕的 `visibleFrame` 计算落点，不再直接用 `petFrame.minY - dockHeight`。
- 纯函数加单测：正常贴下方、底部翻上方、左右夹紧、越界不出屏。

## Capabilities

- `desktop-pet`：快捷栏在屏幕边缘的落点。

## Impact

- 代码：`Pet/PetDockSource.swift`（placement）、`Pet/PetDock.swift`（relayout）。
- 测试：`PetDockLayoutTests` 新增 4 例，共 15 项。
- 不改变：条宽、换行高度、点击与排序逻辑。

## 非目标

- 不做贴边自动吸附或跟随屏幕缩放。
- 不改桌宠窗口自身的 clamp 规则。

## 无新增用户可见入口说明

纯布局修复，按 R0 不需要新增内置操作。
