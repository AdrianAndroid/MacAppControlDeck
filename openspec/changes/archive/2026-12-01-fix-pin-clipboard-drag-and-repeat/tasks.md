## 1. OpenSpec

- [x] 1.1 建立 `fix-pin-clipboard-drag-and-repeat` 变更与 `capture-overlay-parity` delta

## 2. 实现

- [x] 2.1 PinHostingView 手动拖动，控件区排除 96×92
- [x] 2.2 新钉图 makeKeyAndOrderFront + orderFrontRegardless
- [x] 2.3 测试钩子与 closeAll

## 3. 验证

- [x] 3.1 `swift test --filter PinRepeatTests`：2 项全绿（两张窗口 / nonactivating / 尺寸）
- [x] 3.2 `swift test --filter PinPlacementTests`：既有贴图位置用例保持通过（人工验收拖动与重复钉图）

## 4. 收尾

- [x] 4.1 同步规格与 README
- [x] 4.2 归档
