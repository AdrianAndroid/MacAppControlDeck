## 1. OpenSpec

- [x] 1.1 建立 `fix-pet-dock-click-misses` 变更与 `desktop-pet` delta

## 2. 实现

- [x] 2.1 图标 / 刷新格改用 `onTapGesture`
- [x] 2.2 整条手势只保留单行滚动（minDistance 3），换行模式不挂手势
- [x] 2.3 `syncRootView` 按尺寸/宽度缓存，桌宠移动不再重建根视图

## 3. 验证

- [x] 3.1 `swift test --filter PetDockLayoutTests/PetDockSourceTests/PetDockTooltipTests`：25 项全绿
- [x] 3.2 真机真实点击快捷栏图标：前台应用从 ChatGPT 切到被点的 DevEco Studio，一次命中

## 4. 收尾

- [x] 4.1 同步规格与 README
- [x] 4.2 归档
