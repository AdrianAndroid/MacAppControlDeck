# 设计：桌宠快捷栏增加「当前运行的应用」来源

## 1. 现状

| 环节 | 实现 |
| --- | --- |
| 列表来源 | `PetDockView` 读 `DeckState.appButtons`（`buttons.json` 中 `kind == .app`） |
| 排序 | `AppDockOrdering`：点击频率 / 手动 / 最近使用，冷却降权、半衰期、5 秒冻结 |
| 图标 | `DeckState.icon(for:)` 读 `appPath` |
| 点击 | `DeckState.perform` → `QuickActionRunner` 按 `bundleID` 激活 |
| 圆点 | 3 秒轮询 `NSWorkspace.runningApplications`，按 bundleID 命中 |
| 条宽 | `PetDockMetrics.dockWidth(count:)`，`PetDockCenter` 只在按钮增删 / 设置变化时重排 |

问题：列表来源写死在按钮配置上，无法表达「现在正开着什么」。

## 2. 方案

新增一个**只替换列表来源**的开关，其余链路的类型、排序与交互全部复用：

```text
settings.source ──► 列表输入
                     ├─ deckApps    : DeckState.appButtons
                     └─ runningApps : PetDockFeed.apps(...)  (合成 ButtonConfig)
                              │
                              ▼
                    AppDockOrdering.orderedApps(from:)
                              │
                              ▼
                    PetDockView（渲染 / 点击 / 悬停 / 拖动）
```

运行动态应用被合成为**临时 `ButtonConfig`**（不落盘、不出现在手机面板）：

```swift
ButtonConfig(id: "running.<bundleID>",
             kind: .app,
             name: localizedName,
             bundleID: bundleID,
             appPath: bundleURL?.path ?? "",
             sortOrder: 输入序号)
```

- `id` 带前缀，避免与 `buttons.json` 的按钮 ID 冲突；同一 bundleID 的多个进程只保留一个。
- `appPath` 只用于取图标（`DeckState.icon(for:)`），激活只用 `bundleID`，与现有执行路径一致。
- 因为 `kind == .app`，`DeckState.perform`、悬停提示、`recordClick` 全部无需改动。

## 3. 取数范围

```swift
app.activationPolicy == .regular   // 有 Dock 图标，含 Finder
&& !app.isTerminated
&& !bundleID.isEmpty
&& bundleID != Bundle.main.bundleIdentifier
```

- 排除 LSUIElement 菜单栏程序与 XPC / 系统代理，避免出现大量无窗口、无图标项。
- 用 `NSWorkspace.runningApplications`，不需要任何 TCC 权限。
- 纯函数 `PetDockFeed.assemble(running:configured:excluding:)` 负责过滤、去重、排序与合成，便于单元测试；真实快照由 `NSRunningApplication` 映射为 `PetDockRunningApp` 后传入。

## 4. 排序兜底

排序公式不变，只定义「无点击记录」时的输入顺序：

```text
输入顺序 = [Deck 已配置且正在运行的应用，按 Deck 配置顺序]
         + [其余正在运行的应用，按启动时间正序（launchDate 缺失排最后，同时间按 pid）]
```

- 点击频率 / 最近使用：先按 `AppDockOrdering` 规则比较，同分回落到输入顺序，因此兜底即上面的顺序。
- 手动顺序：不做拖拽，直接返回输入顺序（`AppDockOrdering` 手动分支本就原样返回）。
- 5 秒冻结快照改为由视图传入当前顺序：`recordClick(bundleID:currentOrder:)`。现有手机端调用不传参，仍回落到 `appsProvider`，行为不变。

## 5. 刷新与几何

| 时机 | 行为 |
| --- | --- |
| 每 3 秒轮询 | 视图重算运行列表；ID 序列变化才更新并通知 `PetDockCenter.dockContentChanged()` |
| 运行集合数量变化 | 中心重新计算条宽、重新居中，滚动回到最左（重建视图，偏移归零） |
| 切换来源 / 改排序设置 | `settingsChanged()` → 重建视图并按新来源判断显隐 |
| 可显示应用数量为 0 | 隐藏整条，不渲染空胶囊 |
| 桌宠隐藏 / 全屏避让 | 沿用现有 `show` / `hide` 生命周期 |

圆点：`showRunningDot && source == .deckApps` 才渲染；运行来源下强制不显示。

## 6. 取舍与边界

- 不做运行列表的手动排序：列表本身在变，独立持久顺序的插入规则复杂且收益低。
- 不做「前台应用」标记：需要额外监听 `NSWorkspace.didActivateApplicationNotification`，与本次需求无关。
- 两来源外观一致，不加角标或颜色区分，避免视觉噪音；只在设置页说明。
- 应用退出与 `lastClickedID` 清理逻辑不变；运行来源下被点过的应用退出后不会残留变浅状态。
- 轮询仍是 3 秒级，刚启动的应用最多延迟 3 秒出现；这是现有圆点刷新节奏，不额外加通知监听。
