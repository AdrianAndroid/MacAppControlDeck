## 1. OpenSpec

- [x] 1.1 建立 `add-pet-dock-refresh-tile` 变更与 `desktop-pet` 能力 delta

## 2. 实现

- [x] 2.1 `PetDockLayout`：格数（应用 + 可选刷新格）与命中判定纯函数
- [x] 2.2 `PetDockView`：运行来源下最前面渲染刷新格，点击立即重读运行列表并解除排序冻结
- [x] 2.3 `PetDockCenter`：条宽按「应用格数 + 刷新格」计算，保证不裁切
- [x] 2.4 `PetSettingsView`：来源说明补一句刷新按钮

## 3. 验证

- [x] 3.1 `swift test --filter PetDockLayoutTests/PetDockSourceTests/PetDockTooltipTests/AppDockOrderingTests`：29 项全绿
- [ ] 3.2 真机：运行来源下点刷新，新启动应用立即出现；Deck 来源无刷新格；条宽与点击区域正确（留给人工验收）

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/desktop-pet/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-11-30-add-pet-dock-refresh-tile/`

## 备注

- `swift test --filter Pet` 中 `PetV6RigTests/testKeycapRisesAboveKeyboard` 失败（键帽 39 未大于 40），已在改动前基线上复现，属既有失败，与本次改动无关。
