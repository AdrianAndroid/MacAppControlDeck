## 1. OpenSpec

- [x] 1.1 建立 `add-pet-dock-quit-context-menu` 变更与 `desktop-pet` 能力 delta

## 2. 实现

- [x] 2.1 `PetDockTerminator`：按 bundleID 找进程，terminate / forceTerminate
- [x] 2.2 图标 `.contextMenu`：应用名 + 退出应用 + 强制退出；执行后刷新运行列表
- [x] 2.3 刷新格不挂菜单

## 3. 验证

- [x] 3.1 `swift test --filter PetDockSourceTests`：10 项全绿（含空 bundleID / 不存在进程）
- [ ] 3.2 真机：右键图标弹菜单、退出后图标消失（留给人工验收）

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/desktop-pet/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-11-30-add-pet-dock-quit-context-menu/`
