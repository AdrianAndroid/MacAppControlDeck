## 1. OpenSpec

- [x] 1.1 建立 `fix-pet-dock-edge-placement` 变更与 `desktop-pet` delta

## 2. 实现

- [x] 2.1 `PetDockPlacement.origin`：下方优先、底部翻上、四边 4pt 内缩
- [x] 2.2 `relayout` 用桌宠所在屏幕 visibleFrame 取落点

## 3. 验证

- [x] 3.1 `swift test --filter PetDockLayoutTests`：15 项全绿（含 4 个边缘落点用例）
- [x] 3.2 真机：桌宠贴屏幕底部时快捷栏翻到上方；点击最左图标成功激活应用（日志 `Dock 图标 AXPress -> true`）

## 4. 收尾

- [x] 4.1 同步规格与 README
- [x] 4.2 归档
