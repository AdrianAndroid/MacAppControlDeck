# 任务：拖动条移入快捷栏最左侧

## 1. OpenSpec

- [x] 1.1 建立 `move-pet-dock-handle-into-bar` 变更与 desktop-pet delta

## 2. 实现

- [x] 2.1 `PetDockMetrics` 增加 `dockOnly` 与 `leadingInset`，内容宽度 / 条宽 / 列数计入
- [x] 2.2 `PetDockView` 图标起点与 tooltip 锚点加上 `leadingInset`
- [x] 2.3 `PetDockHandlePanel` 改为栏内最左侧 14pt 竖向拖动条，绘制胶囊握把
- [x] 2.4 idle / hover / dragging 三态与开合手光标
- [x] 2.5 `hideDock` / `hideDockOnly` 一并隐藏拖动条
- [x] 2.6 整条栏拖动：`PetDockHostingView` 先交 SwiftUI 再移动窗口，4pt 内仍算点击
- [x] 2.7 拖动中抑制图标点击（标记留到下一次按下才复位），单行溢出模式保留横向滚动

## 3. 验证

- [x] 3.1 `swift test --filter PetDockLayoutTests`：24 项全绿（新增 6 项拖动条 / 整栏拖动用例）
- [x] 3.2 `swift test --filter Pet`：除既有失败 `PetV6RigTests.testKeycapRisesAboveKeyboard`（键帽 39pt 未大于 40pt，改动前同样失败）外全绿
- [x] 3.3 `./Build/build.sh` 通过，`./Build/verify-signing.sh` 保持稳定签名（certificate root = H"145aea72…"）
- [ ] 3.4 人工验收：拖动条与整条栏（含图标处）拖动是否跟手，单击图标是否仍能打开应用

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/desktop-pet/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-12-04-move-pet-dock-handle-into-bar/`
