# 任务：去掉仅栏拖动条，整条栏可拖 + 横向滚动改滚轮

## 1. OpenSpec

- [x] 1.1 建立 `remove-pet-dock-grip-and-wheel-scroll` 变更与 desktop-pet delta

## 2. 实现

- [x] 2.1 删除 `PetDockHandlePanel` / `PetDockGrip` / `PetDockMetrics.leadingInset`，图标回到普通左内边距
- [x] 2.2 仅栏拖动在换行与单行溢出两种模式都生效（4pt 内仍算点击，拖动时吞掉图标点击）
- [x] 2.3 新增 `PetDockScroll` 共享偏移，`PetDockHostingView.scrollWheel` 接管滚轮 / 触控板
- [x] 2.4 普通桌宠模式保留长按横向拖动滚动，仅栏模式禁用该手势避免与窗口拖动抢

## 3. 验证

- [x] 3.1 `swift test --filter PetDockLayoutTests`：22 项全绿（新增整条栏拖动与滚动夹取用例）
- [x] 3.2 `swift test --filter Pet`：除既有失败 `PetV6RigTests.testKeycapRisesAboveKeyboard` 外全绿
- [x] 3.3 `./Build/build.sh` + `./Build/verify-signing.sh` 稳定签名通过
- [ ] 3.4 人工验收：拖动整条栏是否跟手、单击图标是否打开应用、滚轮滚动方向是否正确

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/desktop-pet/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-12-04-remove-pet-dock-grip-and-wheel-scroll/`
