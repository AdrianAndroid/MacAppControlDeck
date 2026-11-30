# 桌宠快捷栏右键菜单：退出 / 强制退出应用

## Why

快捷栏只能切换或启动应用，某个应用卡住或不想要了，还得自己去 Dock / 活动监视器处理。用户希望直接在图标上右键退出。

## What Changes

- 快捷栏应用图标新增右键菜单：第一行显示应用名，下面「退出应用」与「强制退出」两项。
- 「退出应用」调用 `NSRunningApplication.terminate()`（等同正常退出）；「强制退出」调用 `forceTerminate()`。
- 点击后立即刷新运行来源列表，被退出的应用从快捷栏消失；对 Deck 来源同样生效（只退出进程，不影响已保存的按钮配置）。
- 刷新格与空白区域不弹菜单；退出动作抽到 `PetDockTerminator`，空 bundleID / 找不到进程返回 false，不弹错误框。

## Capabilities

- `desktop-pet`：快捷栏右键退出应用。

## Impact

- 代码：`Pet/PetDockView.swift`（图标 contextMenu 与动作）、`Pet/PetDockSource.swift`（`PetDockTerminator`）。
- 测试：`PetDockSourceTests` 新增空 bundleID / 不存在的进程边界。
- 不改变：左键行为、排序、统计、悬停气泡、换行/单行布局。

## 非目标

- 不做「隐藏图标」「结束进程树」「暂停进程」等更多菜单项。
- 不弹二次确认：右键本身是明确操作，强制退出也由用户主动选择。

## 无新增用户可见入口说明

右键菜单挂在该功能已有图标的交互上，沿用「打开桌面宠物」入口，按 R0 不新增内置操作。
