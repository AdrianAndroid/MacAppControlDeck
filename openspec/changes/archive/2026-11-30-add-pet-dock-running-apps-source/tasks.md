# 任务：桌宠快捷栏增加「当前运行的应用」来源

## 0. 设计

- [x] 0.1 现状梳理：列表来源、排序、图标、点击、条宽与圆点
- [x] 0.2 来源切换方案：只替换列表输入，复用 `AppDockOrdering`
- [x] 0.3 运行中应用范围与合成 `ButtonConfig` 规则
- [x] 0.4 无点击记录时的兜底顺序与手动模式行为
- [x] 0.5 刷新、显隐、几何与边界取舍

## 1. 设置与数据

- [x] 1.1 `PetDockSource` 枚举（`deckApps` / `runningApps`）与中文文案
- [x] 1.2 `PetDockSettings.source` 持久化到 `pet.dock.source`，默认 `deckApps`
- [x] 1.3 设置页新增「图标来源」选择器、动态数量文案、手动模式说明
- [x] 1.4 运行来源下运行圆点开关置灰并说明「运行列表全部在运行」

## 2. 列表来源

- [x] 2.1 新增 `PetDockFeed`：`NSRunningApplication` → 快照 → 过滤 / 去重 / 合成按钮项
- [x] 2.2 过滤规则：仅 `.regular`、未终止、有 bundleID，排除本程序
- [x] 2.3 输入顺序：Deck 已配置在前（配置顺序），其余按启动时间正序
- [x] 2.4 `PetDockView` 按来源取列表；运行列表 3 秒轮询并在变化时通知中心

## 3. 排序与点击

- [x] 3.1 `AppDockOrdering.recordClick(bundleID:currentOrder:)` 支持传入冻结快照，默认行为不变
- [x] 3.2 快捷栏点击时传入当前顺序并写入共享统计
- [x] 3.3 验证三种排序模式在运行来源下复用现有规则与冷却

## 4. 显隐与几何

- [x] 4.1 `PetDockCenter` 按来源计算可显示数量，数量为 0 时隐藏
- [x] 4.2 数量变化时重算条宽并重新居中，滚动回到最左
- [x] 4.3 切换来源即时生效，桌宠隐藏 / 全屏避让生命周期不变

## 5. 验证

- [x] 5.1 新增单测：过滤、去重、配置优先、启动时间兜底、来源默认值
- [x] 5.2 新增单测：`recordClick(currentOrder:)` 冻结使用传入顺序
- [x] 5.3 `swift test --filter PetDock` / `--filter PetSettings` / `--filter AppDockOrderingTests`
- [x] 5.4 `swift test --filter Pet` 回归桌宠渲染与设置
- [x] 5.5 `./Build/build.sh` + `./Build/verify-signing.sh` 通过，DR 为稳定签名
- [ ] 5.6 真机切换两种来源并启停应用（待用户在本机确认观感与增删时机）

## 6. 文档与归档

- [x] 6.1 README「桌宠底部快捷栏」补充两种来源说明
- [ ] 6.2 归档到 `openspec/changes/archive/2026-11-30-add-pet-dock-running-apps-source/`
- [x] 6.3 同步 `openspec/specs/desktop-pet/spec.md`
