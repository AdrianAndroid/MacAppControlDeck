## 1. OpenSpec

- [x] 1.1 建立 `fix-pet-dock-quit-refresh` 变更与 `desktop-pet` delta

## 2. 实现

- [x] 2.1 订阅 `didTerminateApplicationNotification` / `didLaunchApplicationNotification` 立即刷新
- [x] 2.2 右键退出后 0.6s / 1.6s 补刷新

## 3. 验证

- [x] 3.1 `swift build` 通过
- [x] 3.2 `swift test --filter PetDockSourceTests/PetDockLayoutTests` 全绿
- [ ] 3.3 真机：右键退出后图标立即消失（留给人工验收）

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/desktop-pet/spec.md`
- [x] 4.2 归档
