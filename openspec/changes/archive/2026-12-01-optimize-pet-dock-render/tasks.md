## 1. OpenSpec

- [x] 1.1 建立 `optimize-pet-dock-render` 变更与 `desktop-pet` delta

## 2. 实现

- [x] 2.1 去掉中心 3 秒 Timer，轮询只枚举一次进程
- [x] 2.2 排序结果按 revision 缓存
- [x] 2.3 图标按路径缓存（PetDockIconCache）
- [x] 2.4 位置未变直接返回；纯位移 setFrameOrigin；已可见不 orderFront；气泡按需隐藏

## 3. 验证

- [x] 3.1 `swift test --filter PetDock*/PetSettingsTests`：31 项全绿
- [x] 3.2 真机点击快捷栏图标仍一次命中（前台从 ChatGPT 切到 DevEco Studio）

## 4. 收尾

- [x] 4.1 同步规格与 README
- [x] 4.2 归档
