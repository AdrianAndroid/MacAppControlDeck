# 设计：拖动条移入快捷栏最左侧

## 现状

```
              ┌────┐        ← PetDockHandlePanel 22×22 悬浮在栏外左上角，间距 6pt
   ┌──────────┴────┴────────────┐
   │ [A][B][C][D][E][F]         │
   └────────────────────────────┘
```

拖动链路本身已经稳定（`beginHandleDrag` / `dragHandleWithMouse` / `endHandleDrag`，用 `NSEvent.mouseLocation` 屏幕坐标算位移），本次只搬位置与改视觉。

## 目标

```
   ┌────────────────────────────┐
   │ ┃  [A][B][C][D][E][F]      │
   └────────────────────────────┘
     ↑ 14pt 竖向拖动条，整栏高
```

## 几何

| 项 | 值 | 说明 |
| --- | --- | --- |
| 拖动条宽度 | `PetDockHandlePanel.gripWidth = 14` | 与栏同高，贴在 `dockFrame.minX` |
| 握把 | 4 × 18pt 圆角胶囊 | 水平居中、垂直居中，永不贴到栏的圆角 |
| 图标起点 | `leadingInset(14) + 2 + paddingX(4) = 20pt` | 握把中线 7pt，握把右缘 9pt，留 11pt 安全距离 |
| 条宽 / 列数 | 把 `leadingInset` 计入内容宽度与 `columns` 可用宽度 | 换行模式不会多数出一列 |
| tooltip 锚点 | 加上 `leadingInset` | 气泡仍对准图标中心 |

`PetDockMetrics` 新增 `dockOnly: Bool = false` 与 `leadingInset`（普通桌宠模式为 0），`PetDockView` 与 `PetDockCenter` 都按当前模式传参。

## 拖动条窗口

`PetDockHandlePanel` 仍是独立 `NSPanel`：拖动时窗口自身不移动，光标始终落在同一个窗口里，`mouseDragged` 不会丢；只移动快捷栏主面板。

`frame(dockFrame:) = NSRect(x: minX, y: minY, width: 14, height: height)` —— 不再夹屏幕边、不再留 6pt 缝，因为快捷栏本身已经被 `PetDockPlacement.clampOrigin` 夹在可见区内。

## 绘制

`HandleView.draw`：

- 悬停或拖动时先画 `inset(dx: 1, dy: 4)`、半径 6 的胶囊底色 `white 0.10`
- 握把：`NSRect(midX-2, midY-9, 4, 18)`，半径 2
  - idle `white 0.30`
  - hover `white 0.65`
  - dragging `white 0.90`
- 光标：`openHand` / 按下 `closedHand`

## 隐藏

`hideDock()`、`hideDockOnly()` 都隐藏拖动条；应用列表为空时栏与条一起消失，不会留下孤零零的握把。

## 整条栏拖动

换行模式下栏内任意位置都能拖，但图标点击必须照旧：

- `PetDockHostingView`（`NSHostingView<PetDockView>` 子类）先 `super.mouseDown/Dragged/Up` 交给 SwiftUI（点击、悬停、右键菜单不动），再调用 `PetDockCenter.beginBarDrag / dragBarWithMouse / endBarDrag`。
- 位移用屏幕坐标，越 4pt 才开始移动窗口，不足 4pt 视为点击——图标照常打开应用。
- 越过阈值后 `isBarDragging = true`，`PetDockView` 的 `activate` 与刷新格点击直接返回，避免「从图标拖走整条栏」顺手打开应用；标记留到下一次 `mouseDown` 才复位，防止 SwiftUI 点击晚于 `mouseUp` 回调。
- `PetDockBarDrag.arms(dockOnly:wrapped:)` 把整条栏拖动限制在「仅栏 + 换行」：单行溢出模式的横向拖动仍用于滚动内容。
- 拖动过程中的悬停气泡主动关闭，松手仍走 `endDockDrag` 保存锚点。

## 验收

- `swift test --filter PetDockLayoutTests`：新增 6 个用例（前导内边距只影响仅栏模式、条宽含拖动条、拖动条落在栏左边缘、整条栏拖动只在仅栏换行模式生效、小位移仍算点击）
- 真机：仅栏模式下握把在栏内最左侧，按住拖动整条栏 1:1 跟手，松手位置重启后保留
- 真机：换行模式下按住图标或空白处同样能拖整条栏，单击图标仍能打开应用，右键菜单正常
