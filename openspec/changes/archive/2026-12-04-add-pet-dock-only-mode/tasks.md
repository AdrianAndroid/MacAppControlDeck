## 1. OpenSpec

- [x] 1.1 建立 `add-pet-dock-only-mode` 变更与 `desktop-pet` delta

## 2. 实现

- [x] 2.1 `PetSettings`：dockOnly、宽度快照、锚点读写
- [x] 2.2 `PetDockCenter`：进入/退出仅栏、锚点落位、手柄拖动与持久化
- [x] 2.3 `PetDockView`：四向手柄 + 悬浮布局（面板 +28pt）
- [x] 2.4 `PetModule`：模式生命周期、菜单勾选项、快捷键语义
- [x] 2.5 `PetSettingsView`：外观 tab 改为「仅快捷栏 / BongoCat / KeyCat」，仅栏模式文案与置灰

## 3. 验证

- [x] 3.1 `swift test --filter PetDockLayoutTests`：18 项全绿（夹取 / 默认落点 / 模式与锚点持久化）
- [x] 3.2 真机：切到仅栏 → 猫消失、栏停在底部居中；拖手柄到新位置，锚点写入 `pet.dockOnly.anchor.1`
- [x] 3.3 真机：切回 BongoCat → 猫与栏恢复；再切仅栏 → 回到拖动后的位置

## 4. 收尾

- [x] 4.1 同步规格与 README
- [x] 4.2 归档
