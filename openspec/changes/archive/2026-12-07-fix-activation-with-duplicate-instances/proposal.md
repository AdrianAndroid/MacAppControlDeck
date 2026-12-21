# 修复：同一 bundleID 多实例时点击「没反应」

## Why

用户报告「快捷栏上只有 Chrome 点不动，其它应用都正常」，真机排查发现 `com.google.Chrome` 同时有 3 个实例：

```
pid=62906 policy=regular     active=false  AX 窗口=0   ← 没有窗口的旧实例
pid=48117 policy=prohibited  active=false  AX 窗口=0   ← Chrome helper 进程
pid=23850 policy=regular     active=true   AX 窗口=1   ← 真正有窗口的实例
```

`AppControl.runningApp(bundleID)` 取的是 `NSWorkspace.runningApplications` 里**第一个**匹配项，命中的往往是 0 窗口的实例；Dock 图标按下去后系统只把菜单栏切到 Chrome，判定又只看「bundleID 是否前台」，于是流水线报成功、屏幕上什么都没出现。

同一现象还有两个变体：
- 目标窗口被最小化：已经在前台 → 直接判成功，不会恢复窗口。
- 目标一个窗口都没有（Chrome 关掉全部窗口）：Dock 点击只给焦点，不会再开窗。

## What Changes

- `AppControl.runningApp(bundleID)` 改为**按实例挑选**：前台实例 > 有 AX 窗口的实例 > regular 策略 > 第一个；新增 `runningApps(bundleID)` 暴露全部实例。
- 判定「已完成」新增条件（仅在已授权辅助功能时生效）：regular 应用必须至少有 1 个**未最小化**窗口，否则继续走后续策略（AXRaise 会取消最小化、切到窗口所在空间）。
- 新增策略「reopen」：regular 应用一个窗口都没有时，用 LSOpen（等价 `open -a`）触发 `applicationShouldHandleReopen`，让应用自己新建窗口。
- 最终反馈如实区分「已在前台但没有窗口」与「窗口没跟过来（权限问题）」。
- 诊断日志的窗口数改为统计该 bundleID 全部实例。

## Capabilities

- `app-control`：激活流水线的实例选择、成功判定与无窗口兜底。

## Impact

- 代码：`Control/AppControl.swift`。
- 行为：Chrome 这类多实例 / 无窗口应用点击后能真正出窗口；其它应用行为不变（只是成功判定更严格，最长多花一次轮询）。
- 不改变：Dock AXPress 首选策略、跨空间切换、最新点击优先闸门。

## 非目标

- 不杀用户进程、不合并同 bundleID 实例。
- 不把窗口可见性当作唯一成功依据（仍以「目标成为前台」为准，只是额外要求存在未最小化窗口）。

## 无新增用户可见入口说明

激活流水线内部修复，沿用既有应用按钮入口，按 R0 不需要新增内置操作。
