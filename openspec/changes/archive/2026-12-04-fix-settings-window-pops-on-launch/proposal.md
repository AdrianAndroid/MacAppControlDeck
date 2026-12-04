# 提案：修复每次启动自动弹出设置窗口

## Why

每次启动 / 重启 MacAppControlDeck，设置窗口都会自己弹出来，即使上次退出时并没有打开它。菜单栏应用启动时只应出现状态栏图标，弹窗属于明显干扰。

根因：`DeckApp` 是 SwiftUI `App`，`body` 里只声明了一个 `Settings` 场景。SwiftUI 在 `AppDelegate.applicationDidFinishLaunching` 之后调用 `AppWindowsController.showInitialWindows()`，把仅有的 `Settings` 场景当成本应用的初始窗口建出来并显示。追踪调用栈确认：

```
-[NSWindow initWithContentRect:styleMask:backing:defer:]
SwiftUI AppWindowsController.makeSettingsWindowController(namespace:item:)
SwiftUI AppWindowsController.showInitialWindows()
SwiftUI AppDelegate.applicationDidFinishLaunching(_:)
```

而设置窗口实际由 `MenuBarController.openSettings(tab:)` 自己创建（标题「设置」），与 SwiftUI 的 Settings 场景无关；该场景纯属历史遗留，只为满足 `App` 的 `body` 必须返回一个 `Scene`。

## What Changes

- 去掉 SwiftUI `App` 外壳（`@main struct DeckApp: App` 与 `Settings { SettingsView() }` 场景），改用 AppKit 主入口 `main.swift`：
  - `NSApplication.shared` → 设置 `AppDelegate` → `setActivationPolicy(.accessory)` → `run()`。
  - 启动不再创建任何初始窗口，状态栏图标与各模块行为不变。
- `MenuBarController.install()` 自建最小主菜单（关于 / 设置… ⌘, / 退出 ⌘Q），保持设置窗口聚焦时 ⌘, 与 ⌘Q 仍可用；编辑、显示、窗口、帮助等 SwiftUI 自动菜单不再提供（本应用无文本编辑主窗口，不影响功能）。
- 深链接 `macappcontroldeck://settings/<tab>`、`pendingSettingsTab` 启动前排队逻辑保持不变。

**非目标**：

- 不改设置窗口的内容、尺寸与 `MenuBarController` 的窗口管理方式。
- 不调整模块注册顺序、自动升级、签名与权限流程。
- 不新增用户可见入口（纯启动行为修复，不涉及 R0）。

## Capabilities

### Modified Capabilities

- `host-app-shell`：启动只驻留菜单栏、不自动弹出任何窗口；设置窗口仅在用户主动打开（菜单 / ⌘, / 深链接）时出现。

## Impact

- 代码：
  - `App/DeckApp.swift`：删除 `@main struct DeckApp: App`，保留 `AppDelegate` 与 `SettingsDeepLink`。
  - `App/main.swift`（新）：AppKit 主入口。
  - `UI/MenuBarController.swift`：`install()` 增加最小主菜单（关于 / 设置… / 退出）。
- 行为：启动时不再出现 SwiftUI Settings 场景窗口；`NSApp.windows` 只剩状态栏与桌宠面板。
- 数据：无新增键、无迁移。
- 测试：`swift test --filter AppDockOrderingTests` 编译校验；真机启动 / 深链接手动验收。
