# 修复：快捷栏右键退出后列表不刷新

## Why

右键「退出应用」后，运行来源的图标仍然留在快捷栏里，要等下一次轮询或手动刷新才消失。`terminate()` 是异步的：点击瞬间进程还在，列表快照自然不会变；原来的实现只在这一个瞬间重读一次，之后没有事件驱动的补偿，用户看到的就是"没刷新"。

## What Changes

- 监听 `NSWorkspace.didTerminateApplicationNotification` / `didLaunchApplicationNotification`：进程真正退出（或被启动）时立即重读运行列表，不再依赖 3 秒轮询。
- 右键退出后再补两次延迟刷新（0.6s / 1.6s），覆盖目标应用退出通知晚于本次渲染的情况。
- 刷新走 `PetDockCenter.dockContentChanged()`，由中心按新快照重排窗口，避免视图状态与实际运行列表脱节。

## Capabilities

- `desktop-pet`：退出后的快捷栏刷新时机。

## Impact

- 代码：`Pet/PetDockView.swift`（通知订阅与延迟刷新）。
- 不改变：菜单项、退出语义、排序、布局。

## 非目标

- 不改 3 秒轮询兜底，也不改手机面板/菜单栏。
