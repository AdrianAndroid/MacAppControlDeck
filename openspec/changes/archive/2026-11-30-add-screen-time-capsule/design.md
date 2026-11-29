# 设计：副屏时间胶囊

## 1. 布局

现有横屏是「3 个 flex 列，每列 main + dock」。胶囊要跨列，所以 `capsule` 模式下 `stage` 切成两行网格：

```css
#frame[data-scene="capsule"] .stage {
  grid-template-rows: minmax(0, 1fr) var(--capsule-h);
}
#frame[data-scene="capsule"] .col-wx { grid-row: 1 / span 2; }      /* 天气列拉全高 */
#frame[data-scene="capsule"] .pet-dock,
#frame[data-scene="capsule"] .cd-dock { display: none; }
#frame[data-scene="capsule"] #capsule {
  grid-column: 1 / span 2; grid-row: 2;
}
```

- 三栏壳都保留，`data-frames="on"` 的描边规则不用改（避免了 `display: contents` 拆壳导致边框丢失的问题）。
- 胶囊宽度 = 两栏 + 中间 gap，左边缘贴时钟卡、右边缘贴月历卡、底边贴天气卡，**全部自动对齐，不写死像素**。
- 竖屏：胶囊置底通栏，高度同样按档位；`pet-dock` 本来竖屏就隐藏。

### 高度三档

```text
--capsule-h: 104px（紧凑） | 120px（标准，默认） | 150px（舒展）
```

小号尺寸（`--scale: .82`）按同一倍率换算，配置存档位枚举而非像素。

比例参考：窗口 980px 宽时两栏约 622px，120px → 5.2:1，150px → 4.1:1，原生世界是 3.4:1。183px 才等于原生比例，但会把上方卡片压得过矮，不提供。

## 2. 主题

三套配色，原样取自 WorkdaySwitch（`styles.css` 的 `:root` / `[data-theme]`）：

| 主题 | 页面底色 | 胶囊外壳 | 正文 / 次要 |
|---|---|---|---|
| light | `#ece8e1 → #e4dfd6` | `#f8f7f2 → #e0e2da` | `#1c1b19` / `#6f6a62` |
| dusk | `#3a3739 → #302d2f` | `#4b4648 → #2b282a` | `#f2efea` / `#aba6a0` |
| dark | `#2b292b → #232123` | `#3d3a3c → #232122` | `#ece9e4` / `#9d9892` |

`pets` 模式保持现状：`#000` 底、`rgba(255,255,255,.045)` 卡片、`.10~.16` 白描边、`#fff` 字。

### 必须先把颜色 token 化

现有页面里 `rgba(255,255,255,…)` 直接散落在几十处（卡片底 `.045`、描边 `.07 / .12 / .16`、文字 `.82 / .72 / .38`）。整窗换肤前要抽出语义变量，两套主题只是给变量赋值：

```css
--bg / --bg-2      页面底色
--card / --card-line  卡片底 / 描边
--ink / --ink-dim  主字 / 次要字
--ring-1 / --ring-2 胶囊外壳
```

任何一处继续写死白色，换肤就会漏。

## 3. 引擎移植

来源：`WorkdaySwitch/engine.js`（58 KB，零依赖）。保留世界层 / 透镜层 / 生活层，裁掉阶段编辑器、节点条、败子 tag、面板交互。

**已验证必须改的两处（原型里已改并跑通）**：

1. **球半径按宽度算会被撑出框**
   `var r = (s.lensR || LENS_R) * box.w;` → 宽胶囊（>5:1）时球比框还高。
   改为 `Math.min((s.lensR || LENS_R) * box.w, box.h * 0.46)`。

2. **镜内时间徽章同样按宽度定尺寸**
   `bw = box.w * 0.112 / bh = box.w * 0.036` → 会长得比球还大。
   改为以 `base = Math.min(box.w, box.h * 3.4)` 为基准，等价于"按 3.4:1 换算"。

另外两处：

3. **外环厚度**：`RING = 0.0269 × 宽度` 到 622px 宽时是 17px 的"厚轮胎"，应改为按高度取 8–10px。
4. **两幕循环**：`SEG = { day: 780, night: 660 }`，`t=0.5` 处镜头硬切回最左。接真实墙钟必须放弃两幕，改 `t = (now - dayStart) / 1440` 单趟；是否保留演示循环属待定项。

**性能**：逻辑画布 136×40 ≈ 5.4k 像素，逐像素 `getImageData` 预生成去色 / 上色两份离屏画布；生活层 8 fps。需 `visibilitychange` 暂停 rAF、`prefers-reduced-motion` 降为静态帧。

**已验证的坑**：胶囊容器 `display:none` 时 canvas 尺寸为 0，引擎按 1×1 绘制会算出负半径抛 `IndexSizeError`，并把同帧的表盘绘制一起带崩。渲染前必须判断尺寸。

## 4. 配置

```text
screen.display.scene        "pets" | "capsule"          默认 pets
screen.capsule.height       "compact" | "normal" | "tall"  默认 normal
screen.capsule.schedule     七段开始分钟（Int），缺省用默认表
```

`/api/screen/display` 响应增加：

```json
{ "scene": "capsule",
  "capsule": { "height": "normal",
               "schedule": [510, 570, 600, 720, 840, 1260, 1290] } }
```

副屏只负责画，阶段判定与场景选择沿用 Swift 算好下发的方式（与下班倒计时一致）。

## 5. 设置页

```text
设置 → 副屏
  桌面模块         ○ 桌宠 + 下班倒计时   ● 时间胶囊
  时间胶囊·外观    胶囊高度  ○紧凑 ○标准 ○舒展      （立即生效）
  时间胶囊·作息    七行时间选择（起床 / 上班通勤 / 上午工作 / 午休 /
                  下午工作 / 下班通勤 / 回家休息）
                  [按上下班时间重新对齐]  [恢复默认]
                  顺序必须递增，每段至少 10 分钟；跨夜自动接次日
```

- 校验在写入前做，不合法只提示、不落盘（引擎 `buildSchedule` 抛错时保持旧表）。
- 切到 `pets` 时 `petVisible` / `offWork.enabled` 原样保留，不入库覆盖。

## 6. 原型

`Prototype/time-capsule/`（未提交到主工程，纯静态）：

- 复用原版 `engine.js`，真实滚动、拖动、镜内主角、月亮星星都在跑
- 支持 `?mode=pets|capsule&dock=120|150|183&t=分钟&play=0&still=1`
- 设置窗口是 HTML 草案，用于确认信息层级，不是最终实现
- 截图见 `Prototype/time-capsule/shots/`
