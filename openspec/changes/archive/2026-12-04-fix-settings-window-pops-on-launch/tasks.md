# 任务：修复每次启动自动弹出设置窗口

## 1. 定位

- [x] 1.1 复现：正常退出 / 重新启动 App 后设置窗口自动出现
- [x] 1.2 确认 `MenuBarController.openSettings` 未被调用（插桩日志）
- [x] 1.3 lldb 抓取窗口创建栈：`AppWindowsController.showInitialWindows()` → `makeSettingsWindowController`

## 2. 实现

- [x] 2.1 删除 `@main struct DeckApp: App` 与 `Settings` 场景
- [x] 2.2 新增 `App/main.swift`：`NSApplication` + `AppDelegate` + `.accessory` + `run()`
- [x] 2.3 `MenuBarController.install()` 增加最小主菜单（关于 / 设置… / 退出）
- [x] 2.4 保留深链接排队与 `pendingSettingsTab` 行为

## 3. 验证

- [x] 3.1 构建安装，冷启动不再出现任何窗口，只有菜单栏图标
- [x] 3.2 `open 'macappcontroldeck://settings/pet'` 能打开设置窗口并定位到桌面宠物
- [x] 3.3 设置窗口聚焦时 ⌘, / ⌘Q 仍生效
- [x] 3.4 `swift test --filter AppDockOrderingTests` 编译与用例通过
