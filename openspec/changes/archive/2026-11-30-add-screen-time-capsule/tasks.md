# 任务：副屏时间胶囊

> 状态：**进行中**。基础层、配置层、页面渲染层已完成并在本机验证，剩验收与归档。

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

- [x] 2.1 `stage` 在 `capsule` 模式切两行网格，天气列 `grid-row: 1 / span 2`
- [x] 2.2 新增 `#capsule` 容器，`grid-column: 1 / span 2 / grid-row: 2`
- [x] 2.3 胶囊模式下隐藏 `.pet-dock` 与 `.cd-dock`
- [x] 2.4 竖屏规则：胶囊置底通栏
- [x] 2.5 高度三档 `--capsule-h: 104 / 120 / 150`（由 `/api/screen/capsule` 的 `height` 下发）

## 3. 胶囊渲染

- [x] 3.1 把 `Prototype/time-capsule/engine.js` 移入 `Panel/Screen/capsule-engine.js`，由 `ScreenHTML` 以 `%%CAPSULE_ENGINE%%` 注入（不新增静态路由，也不手工粘贴 58KB）
- [x] 3.2 胶囊模块用独立 IIFE 命名空间，不污染桌宠那套全局变量
- [x] 3.3 球半径 `min(0.133·w, 0.46·h)`；镜内徽章以 `min(w, 3.4h)` 为基准
- [x] 3.4 容器尺寸为 0 时跳过绘制（避免负半径抛错）
- [x] 3.5 时间基准跨重载持久化（sessionStorage 记 `baseT / baseAt`），整页重载后继续接着走
- [x] 3.6 `visibilitychange` 暂停 rAF；`prefers-reduced-motion` 静态帧
- [x] 3.7 每秒对时：主题与场景按场景表推导，整窗同步 `data-theme`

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

## 6. 主题适配（验收反馈：浅色下文字太浅 / 卡片与胶囊不协调）

- [x] 6.0.1 主题令牌同时挂到 `:root`：`html/body` 的 `color` 与未显式设色的元素（大号温度等）跟着换肤
- [x] 6.0.2 表盘 canvas 的数字 / 指针改从 `--ink` 解析，不再写死 `#fff`
- [x] 6.0.3 浅色次要文字 `--muted` 压深到 `#5d5850`，小字在米底上够读
- [x] 6.0.4 胶囊模式三张卡改用主题化玻璃面板（`--card-bg / --card-line / --card-shadow`），pets 模式保持无底色
- [x] 6.0.5 浮动控制条在胶囊模式移到时钟卡左上角，不再压住月历标题与星期行
- [x] 6.0.6 天气列在胶囊模式：预报行放大 + 细分隔线，整块在剩余高度里居中
- [x] 6.0.7 单测补断言：`:root[data-theme]`、`documentElement.dataset.theme`、禁止 `fillStyle='#fff'`、卡片材质令牌

## 6. 验收

- [x] 6.1 `swift test --filter ScreenHTMLTests` 通过（补胶囊结构与主题 token 断言）
- [x] 6.2 两种模式切换后布局不塌，`data-frames="on"` 描边仍正确
- [ ] 6.3 真实副屏连续运行 30 分钟，观察 CPU 与是否累积漂移（时间由 `Date.now()` 重算，理论上不会累积漂移；留作运行期观察，不阻塞归档）
- [x] 6.4 递增 `ScreenHTML.version` 让客户端自动刷新（本轮改到 `2026-11-29.12`）
- [x] 6.5 归档到 `openspec/changes/archive/YYYY-MM-DD-add-screen-time-capsule/` 并同步 `openspec/specs/remote-web-panel/spec.md`
