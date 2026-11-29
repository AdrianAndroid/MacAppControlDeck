# 任务：副屏时间胶囊

> 状态：**进行中**。基础层（主题令牌）与配置层（Swift 设置 + 接口 + 设置页 + 单测）已完成，待做页面渲染层。

## 0. 前置（已拍板 2026-11-29）

- [x] 0.1 时间口径：**真实 1×**——开页对齐当前钟点，拖动只重设基准，之后 1 秒真实时间 = 1 秒剧情时间
- [x] 0.2 主题：跟场景（与 WorkdaySwitch 原引擎一致）
- [x] 0.3 周末：共用同一套作息，暂不区分
- [x] 0.4 窗口形态：沿用现有副屏全屏 / 浮窗与大屏设置，不新增

## 1. 主题 token 化（先做，否则换肤必漏）

- [x] 1.1 抽出 `--bg / --bg-2 / --ink / --ink-92 / --ink-82 / --muted / --ink-72 / --ink-38 / --tint-1…6 / --chrome-bg / --frame-rgb`
- [x] 1.2 清掉散落的 `rgba(255,255,255,…)` 与 `#1c1c1e / #f2f2f7`，全部改走 token（SVG 表现属性除外，浏览器不支持 `var()`）
- [x] 1.3 `pets` 模式令牌值与原字面量完全一致，视觉零变化（已截图核对）
- [x] 1.4 预置 `#frame[data-theme="light|dusk|dark"]` 覆盖，胶囊模式切主题时只换 data 属性

## 2. 布局

- [ ] 2.1 `stage` 在 `capsule` 模式切两行网格，天气列 `grid-row: 1 / span 2`
- [ ] 2.2 新增 `#capsule` 容器，`grid-column: 1 / span 2 / grid-row: 2`
- [ ] 2.3 胶囊模式下隐藏 `.pet-dock` 与 `.cd-dock`
- [ ] 2.4 竖屏规则：胶囊置底通栏
- [ ] 2.5 高度三档 `--capsule-h: 104 / 120 / 150`（由 `/api/screen/capsule` 的 `height` 下发）

## 3. 胶囊渲染

- [ ] 3.1 把 `Prototype/time-capsule/engine.js` 移入 `Panel/Screen/capsule-engine.js`，由 `ScreenHTML` 以 `%%CAPSULE_ENGINE%%` 注入（不新增静态路由，也不手工粘贴 58KB）
- [ ] 3.2 胶囊模块用独立 IIFE 命名空间，不污染桌宠那套全局变量
- [ ] 3.3 球半径 `min(0.133·w, 0.46·h)`；镜内徽章以 `min(w, 3.4h)` 为基准
- [ ] 3.4 容器尺寸为 0 时跳过绘制（避免负半径抛错）
- [ ] 3.5 时间基准跨重载持久化（sessionStorage 记 `baseT / baseAt`），整页重载后继续接着走
- [ ] 3.6 `visibilitychange` 暂停 rAF；`prefers-reduced-motion` 静态帧
- [ ] 3.7 每秒对时：主题与场景按场景表推导，整窗同步 `data-theme`

## 4. 配置与接口

- [x] 4.1 新增 `ScreenCapsuleConfig`（module / height / starts）+ `normalized` 兜底，不塞进 `ScreenDisplayConfig`
- [x] 4.2 新增 `GET /api/screen/capsule` 下发配置
- [x] 4.3 变更后 `ScreenEventHub.notifyChange()`，副屏下一轮长轮询即刷新
- [x] 4.4 作息校验（严格递增、每段 ≥10 分钟、跨夜段）在 Swift 侧收口 + 13 项单测

## 5. 设置页

- [x] 5.1 「桌面模块」单选（`pets` / `capsule`）
- [x] 5.2 「胶囊高度」三档单选，改动立即下发
- [x] 5.3 「作息时间」七行时间选择 + 每段时长 + 非法输入红字提示且不写入
- [x] 5.4 「按上班时间重新对齐」「恢复默认」

## 6. 验收

- [ ] 6.1 `swift test --filter ScreenHTMLTests` 通过（补胶囊结构与主题 token 断言）
- [ ] 6.2 两种模式切换后布局不塌，`data-frames="on"` 描边仍正确
- [ ] 6.3 真实副屏连续运行 30 分钟，观察 CPU 与是否累积漂移
- [ ] 6.4 递增 `ScreenHTML.version` 让客户端自动刷新（页面改动时）
- [ ] 6.5 归档到 `openspec/changes/archive/YYYY-MM-DD-add-screen-time-capsule/` 并同步 `openspec/specs/remote-web-panel/spec.md`
