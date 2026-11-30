## 1. OpenSpec

- [x] 1.1 建立 `add-pet-dock-wrap-layout` 变更与 `desktop-pet` 能力 delta

## 2. 实现

- [x] 2.1 `PetDockSettings.wrapRows`（默认开，`pet.dock.wrap` 持久化）
- [x] 2.2 `PetDockMetrics`：按桌宠宽度的列数、行数、换行高度与条宽
- [x] 2.3 `PetDockLayout.wrappedTarget` 二维命中；`PetDockView` 换行布局、点击与气泡
- [x] 2.4 `PetDockCenter` 按换行高度/宽度重排窗口
- [x] 2.5 `PetSettingsView` 开关与说明

## 3. 验证

- [x] 3.1 `swift test --filter PetDockLayoutTests`：11 项全绿（列数/行数/高度/条宽/二维命中/设置默认与持久化）
- [ ] 3.2 真机：多图标时换行铺开、点击命中正确；关闭开关回到单行滚动（留给人工验收）

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/desktop-pet/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-11-30-add-pet-dock-wrap-layout/`
