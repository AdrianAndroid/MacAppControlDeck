# 任务：副屏时间胶囊

> 状态：**未开始**。方案已记录，等「待定」项拍板后按序执行。

## 0. 前置

- [ ] 0.1 拍板时间口径（真实墙钟 / 两幕演示）
- [ ] 0.2 拍板主题跟场景还是跟钟点
- [ ] 0.3 拍板工作日 / 周末是否分开
- [ ] 0.4 确认副屏窗口形态（全屏 / 浮窗）与白天底色是否压暗

## 1. 主题 token 化（先做，否则换肤必漏）

- [ ] 1.1 `Screen/index.html` 抽出 `--bg / --card / --card-line / --ink / --ink-dim / --ring-1 / --ring-2`
- [ ] 1.2 清掉散落的 `rgba(255,255,255,…)` 硬编码，全部改走 token
- [ ] 1.3 `pets` 模式复制现有黑玻璃取值，确保像素级不变

## 2. 布局

- [ ] 2.1 `stage` 在 `capsule` 模式切两行网格，天气列 `grid-row: 1 / span 2`
- [ ] 2.2 新增 `#capsule` 容器，`grid-column: 1 / span 2 / grid-row: 2`
- [ ] 2.3 胶囊模式下隐藏 `.pet-dock` 与 `.cd-dock`
- [ ] 2.4 竖屏规则：胶囊置底通栏
- [ ] 2.5 高度三档 `--capsule-h: 104 / 120 / 150`，小号按 `.82` 换算

## 3. 胶囊渲染

- [ ] 3.1 从 `engine.js` 裁出世界层 / 透镜层 / 生活层，去掉编辑器与节点条
- [ ] 3.2 内联进 `Screen/index.html`（不新增静态路由）
- [ ] 3.3 球半径改为 `min(0.133·w, 0.46·h)`；镜内徽章以 `min(w, 3.4h)` 为基准
- [ ] 3.4 外环厚度改为按高度取 8–10px
- [ ] 3.5 容器尺寸为 0 时跳过绘制（避免负半径抛错）
- [ ] 3.6 `visibilitychange` 暂停 rAF；`prefers-reduced-motion` 静态帧
- [ ] 3.7 每秒对时，场景与主题按选定口径推导

## 4. 配置与接口

- [ ] 4.1 `ScreenDisplayConfig` 增 `scene` / `capsule.height` / `capsule.schedule`，带 `normalized` 兜底
- [ ] 4.2 `/api/screen/display` 下发 `scene` 与 `capsule`
- [ ] 4.3 变更后递增 revision，副屏下一轮轮询即生效

## 5. 设置页

- [ ] 5.1 「桌面模块」单选（pets / capsule）
- [ ] 5.2 「胶囊高度」三档单选，改动立即下发
- [ ] 5.3 「作息时间」七行时间选择 + 校验提示
- [ ] 5.4 「按上下班时间重新对齐」「恢复默认」（待定项 5 决定保留与否）

## 6. 验收

- [ ] 6.1 `swift test --filter ScreenHTMLTests` 通过（补胶囊结构与主题 token 断言）
- [ ] 6.2 两种模式切换后布局不塌，`data-frames="on"` 描边仍正确
- [ ] 6.3 真实副屏连续运行 30 分钟，观察 CPU 与是否累积漂移
- [ ] 6.4 递增 `ScreenHTML.version` 让客户端自动刷新
- [ ] 6.5 归档到 `openspec/changes/archive/YYYY-MM-DD-add-screen-time-capsule/` 并同步 `openspec/specs/remote-web-panel/spec.md`
