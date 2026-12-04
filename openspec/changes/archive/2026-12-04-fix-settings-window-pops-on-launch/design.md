# 设计：设置窗口不再随启动弹出

## 根因

SwiftUI `App` 的初始窗口选择规则：`AppWindowsController.showInitialWindows()` 会为本应用的场景创建「初始窗口」。本项目 `body` 里唯一的场景是 `Settings`，于是 SwiftUI 在启动完成时调用 `makeSettingsWindowController(namespace:item:)` 并把设置窗口显示出来。

`MenuBarController.openSettings(tab:)` 自己创建标题为「设置」的 `NSWindow`，与 SwiftUI 场景窗口是两个不同对象。日志证实启动瞬间 `openSettings` 未被调用，窗口已经存在，且标题为 SwiftUI 风格「“Mac 应用快捷控制台”设置」。

## 方案对比

1. **保留 Settings 场景，启动后隐藏窗口**：需要在 `showInitialWindows()` 之后异步找到 SwiftUI 窗口并 `orderOut`，仍有闪现风险，且依赖窗口识别启发式。
2. **换成 `WindowGroup` / `MenuBarExtra` 占位场景**：前者启动同样会显示初始窗口；后者会额外增加一个菜单栏图标。
3. **改用 AppKit 主入口（采纳）**：应用本来就是 AppKit 驱动（状态栏 `NSStatusItem`、`NSMenu`、模块生命周期、自定义设置窗口）。去掉 SwiftUI `App` 外壳即可彻底消除场景初始窗口逻辑，改动集中在一个文件加一个入口文件。

## 主菜单

SwiftUI 之前顺带提供应用菜单（关于 / 设置… ⌘, / 退出 ⌘Q 等）。去掉 `App` 后由 `MenuBarController` 自建最小主菜单，保持两个最常用快捷键：

- 关于 Mac 应用快捷控制台 → `orderFrontStandardAboutPanel`
- 设置…（⌘,）→ 现有的 `openSettingsFromMenu`
- 退出（⌘Q）→ `quit`

编辑 / 显示 / 窗口 / 帮助菜单不再提供：应用没有需要文本编辑或窗口管理的主窗口，设置窗口本身用标题栏按钮即可关闭。

## 风险

- `@NSApplicationDelegateAdaptor` 不再存在，`AppDelegate` 必须在 `main.swift` 里手动设置为 `NSApp.delegate`，并在 `run()` 前设置 `.accessory`。
- 应用的 `NSApplication` 初始化交给 AppKit 后，Sparkle 的 `SPUStandardUpdaterController(startingUpdater:)` 仍在 `applicationDidFinishLaunching` 之后启动，行为不变。
