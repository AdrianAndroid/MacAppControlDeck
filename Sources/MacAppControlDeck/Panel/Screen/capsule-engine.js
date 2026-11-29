/* WorkdaySwitch · engine.js
 * 时间轴 + 场景绘制 + 玻璃球透镜。
 * 约束：不出现 document / window / localStorage。canvas 由外壳注入。
 * 用法：
 *   const r = WDS.createRenderer({ makeCanvas: (w, h) => document.createElement('canvas') });
 *   r.draw(ctx, state, { x, y, w, h });
 */
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.WDS = api;
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  'use strict';

  /* 逻辑像素网格：136 × 40 = 3.4 : 1，与胶囊内容区 3.406 : 1 对齐 */
  var LW = 136;
  var LH = 40;
  var FLOOR_Y = 26;      /* 室内场景地板线 */

  /* ---------------- 时间映射（t 0..1 → 一天里的第 0..1440 分钟） ----------------
     匀速：播放进度与一天 24 小时严格成正比，球在横轴上的速度恒定。
     0 分钟对应"第一个阶段的开始"，具体钟点由阶段表决定（默认 06:00 起床）。
     以后接真实时间/日历事件时，把这里的 t 换成 (now - dayStart)/86400000 即可。 */
  /* ---------------- 时间 ↔ 进度：一轮分两幕 ----------------
     第一幕 = 起床 → 回家休息（白天）/ 第二幕 = 回家休息 → 次日起床（夜里）。
     两幕各占半轮 45 秒，各自从 0% 走到 100%，所以球每轮横扫两遍：
     白天走到最右端正好是"到家"，此刻硬切翻页、球回到最左开始夜里那一遍。
     钟点照旧连续（21:30 → 08:30 不断），只断镜头。 */
  var SEG = { day: 780, night: 660 };

  function normMin(min) {
    return ((min % 1440) + 1440) % 1440;
  }
  /* 当前这一段（白天 or 夜里）内部走到了几成 */
  function segU(min) {
    var m = normMin(min);
    if (m < SEG.day) return SEG.day ? m / SEG.day : 0;
    return SEG.night ? (m - SEG.day) / SEG.night : 0;
  }
  function minutesAt(t) {
    var u = t - Math.floor(t);
    if (u < 0.5) return SEG.day * (u / 0.5);
    return SEG.day + SEG.night * ((u - 0.5) / 0.5);
  }
  function tAt(min) {
    var u = segU(min);
    return normMin(min) < SEG.day ? 0.5 * u : 0.5 + 0.5 * u;
  }

  /* ---------------- 场景 = 一张街景底图 ----------------
     scene 只负责"房间长什么样"，不再携带时间：时间全在阶段表里。
     axMin/axMax = 这个房间里主角的合法站位区间（受床/椅子/工位等陈设约束）。 */
  var SCENES = [
    { id: 'morning', name: '公寓晨光', theme: 'light', axMin: 19, axMax: 26 },
    { id: 'metroAM', name: '早高峰地铁', theme: 'light', axMin: 22, axMax: 110 },
    /* follow: 站位跟着球走（办公室是一排同样的工位，人跟着镜头挪看不出来）。
       床上/床边的房间不能 follow，否则床会跟着人滑。 */
    { id: 'office',  name: '办公室日光', theme: 'light', axMin: 18, axMax: 112, follow: true },
    { id: 'metroPM', name: '晚高峰地铁', theme: 'dusk',  axMin: 22, axMax: 110 },
    { id: 'night',   name: '跨夜梦境', theme: 'dark',  axMin: 68, axMax: 68 }
  ];
  var SCENE_BY_ID = {};
  for (var si = 0; si < SCENES.length; si++) SCENE_BY_ID[SCENES[si].id] = SCENES[si];
  function sceneIndexById(id) {
    for (var i = 0; i < SCENES.length; i++) if (SCENES[i].id === id) return i;
    return 0;
  }

  /* ---------------- 阶段表：一天切成几段，每段的钟点可改 ----------------
     start = 这一阶段的开始钟点（0..1439，午夜起算的分钟）。
     结束时间不单独存：就是下一阶段的开始，最后一段绕回第一段——这样永远首尾相接、没有缝。
     bands = 阶段内的动作带，f 是"阶段内的相对位置" 0..1。
     用相对位置而不是绝对分钟：改阶段时长，动作按比例拉伸，不会把某段动作挤没。 */
  var DEFAULT_SCHEDULE = [
    { id: 'wake', name: '起床', scene: 'morning', start: 510,   /* 08:30 */
      lens: '闹钟轰鸣 · SMF 唤醒',
      bands: [
        { f: 0,    pose: 'sitBed' },
        { f: 0.40, pose: 'stand' },
        { f: 0.62, pose: 'walk', dx: 6 }
      ] },
    { id: 'commuteAM', name: '通勤', scene: 'metroAM', start: 570,  /* 09:30 */
      lens: '早高峰穿梭 · 灵蝶伴行',
      bands: [{ f: 0, pose: 'strap' }] },
    { id: 'workAM', name: '上午工作', scene: 'office', start: 600,   /* 10:00 */
      lens: '上午开工 · 屏幕里藏着小橘猫',
      bands: [{ f: 0, pose: 'sitType' }] },
    { id: 'lunch', name: '中午休息', scene: 'office', start: 720,    /* 12:00 */
      lens: '午饭时间 · 便当与窗光',
      bands: [{ f: 0, pose: 'sitLunch' }] },
    { id: 'workPM', name: '下午工作', scene: 'office', start: 840,   /* 14:00 */
      lens: '下午的工位 · 键盘、摸鱼、打盹',
      bands: [
        { f: 0,    pose: 'sitType' },
        { f: 0.34, pose: 'sitStretch' },
        { f: 0.46, pose: 'sitPhone' },
        { f: 0.72, pose: 'sitSleep' },
        { f: 0.88, pose: 'sitType' }
      ] },
    { id: 'commutePM', name: '通勤', scene: 'metroPM', start: 1260,  /* 21:00 */
      lens: 'SuperMataFly 星夜穿行',
      bands: [{ f: 0, pose: 'strap' }] },
    { id: 'rest', name: '回家休息', scene: 'night', start: 1290,     /* 21:30 */
      lens: 'SuperMataFly 跨夜伴飞',
      bands: [
        { f: 0,    pose: 'sitBed' },     /* 21:30 到家，坐床边 */
        { f: 0.08, pose: 'stand' },      /* 22:23 起身洗漱 */
        { f: 0.16, pose: 'sitPhone' },   /* 23:16 刷手机 */
        { f: 0.34, pose: 'lieBed' },     /* 01:14 钻进被窝 */
        { f: 0.80, pose: 'lieTurn' }     /* 06:18 翻身，快该起了 */
      ] }
  ];

  /* 球心轨道：一天的 0 分钟在最左，1440 分钟在最右，线性走一遍。
     两端各留 0.15，保证球完全落在胶囊内容区里（球半径 0.133）。 */
  var LENS_X0 = 0.150;
  var LENS_X1 = 0.850;
  var LENS_R = 0.133;   /* 球半径 / 内容宽（实测 145/545 直径） */

  /* 某一分钟时球心在世界坐标（0..LW）里的位置——主角站位、可见性都拿它算 */
  function lensWorldX(min) {
    return LW * (LENS_X0 + (LENS_X1 - LENS_X0) * segU(min));
  }

  var SCHED = null;   /* 派生表：由阶段表算出来的绝对区间 + 每场景站位 */

  function buildSchedule(list) {
    var src = [];
    for (var i = 0; i < list.length; i++) {
      var b = list[i];
      src.push({ id: b.id, name: b.name, scene: b.scene, start: ((b.start % 1440) + 1440) % 1440,
                 lens: b.lens, bands: b.bands.slice(0) });
    }
    if (src.length < 2) throw new Error('阶段至少 2 段');
    var dayStart = src[0].start;
    for (var j = 0; j < src.length; j++) {
      src[j].off = ((src[j].start - dayStart) % 1440 + 1440) % 1440;
    }
    /* 不静默排序：按面板里的顺序必须严格递增，颠倒了就报错让用户改回来，
       否则"上午工作 06:40"会被悄悄挪到一天最后，看着像 bug */
    for (var k = 1; k < src.length; k++) {
      if (src[k].off <= src[k - 1].off) {
        throw new Error('阶段顺序不对：' + src[k].name + ' 要比 ' + src[k - 1].name + ' 晚');
      }
    }

    /* 1) 每段的时间区间 */
    var stages = [];
    for (var m = 0; m < src.length; m++) {
      var from = src[m].off;
      var to = (m + 1 < src.length) ? src[m + 1].off : 1440;
      if (to - from < 10) throw new Error('每段至少 10 分钟：' + src[m].name);
      stages.push({
        index: m, id: src[m].id, name: src[m].name, sceneId: src[m].scene,
        from: from, to: to, lens: src[m].lens || '',
        theme: SCENE_BY_ID[src[m].scene] ? SCENE_BY_ID[src[m].scene].theme : 'light',
        src: src[m].bands, bands: []
      });
    }

    /* 2) 每段的站位：取本段中点那一刻球心的位置，再夹到该房间陈设允许的站位区间。
          为什么不按场景统一取：办公室横跨 9 小时，球会走 36 格，一个站位罩不住整段。
          改时间段 → 站位自动重算，主角始终在那个阶段的镜子中央。 */
    var sceneX = {};
    for (var q = 0; q < stages.length; q++) {
      var st0 = stages[q];
      var sc = SCENE_BY_ID[st0.sceneId];
      var wx = Math.round(lensWorldX((st0.from + st0.to) / 2));
      if (sc) wx = Math.max(sc.axMin, Math.min(sc.axMax, wx));
      st0.ax = wx;
      if (sceneX[st0.sceneId] == null) sceneX[st0.sceneId] = wx;
    }

    /* 3) 动作带：相对位置 → 绝对区间 */
    for (var r = 0; r < stages.length; r++) {
      var st = stages[r], span = st.to - st.from, base = st.ax;
      var scn = SCENE_BY_ID[st.sceneId] || {};
      var bs = st.src;
      for (var n = 0; n < bs.length; n++) {
        var bf = (bs[n].f == null) ? (n / Math.max(1, bs.length)) : bs[n].f;
        var bt = (n + 1 < bs.length) ? ((bs[n + 1].f == null) ? 1 : bs[n + 1].f) : 1;
        st.bands.push({
          pose: bs[n].pose,
          from: st.from + bf * span,
          to: st.from + Math.max(bf + 0.0001, bt) * span,
          x: base,
          x2: (bs[n].dx == null) ? null : Math.max(0, Math.min(LW - 11, base + bs[n].dx)),
          follow: !!scn.follow, lo: scn.axMin == null ? 0 : scn.axMin, hi: scn.axMax == null ? LW : scn.axMax
        });
      }
    }

    for (var z = 0; z < stages.length; z++) delete stages[z].src;
    SEG.day = stages[stages.length - 1].from;
    SEG.night = 1440 - SEG.day;
    return { dayStart: dayStart, stages: stages, sceneX: sceneX, split: SEG.day, bands: [].concat.apply([], stages.map(function (z) { return z.bands; })) };
  }

  SCHED = buildSchedule(DEFAULT_SCHEDULE);

  function setSchedule(list) {
    SCHED = buildSchedule(list);
    return SCHED;
  }
  function getSchedule() {
    return SCHED;
  }
  function scheduleConfig() {
    return SCHED.stages.map(function (s2) { return { id: s2.id, name: s2.name, start: ((s2.from + SCHED.dayStart) % 1440) }; });
  }

  function stageAt(min) {
    var list = SCHED.stages;
    for (var i = 0; i < list.length; i++) {
      if (min >= list[i].from && min < list[i].to) return list[i];
    }
    return list[list.length - 1];
  }

  /* 分钟（自一天起点）→ 钟点文本 */
  function clockText(min) {
    var m = ((Math.floor(min) + SCHED.dayStart) % 1440 + 1440) % 1440;
    var h = Math.floor(m / 60), mm = m % 60;
    return (h < 10 ? '0' : '') + h + ':' + (mm < 10 ? '0' : '') + mm;
  }

  /* 当前阶段的时段，如 "09:00 - 12:00" */
  function stageSpan(min) {
    var st = stageAt(min == null ? 0 : min);
    /* 跨零点的那段写成"21:30 - 次日 08:30"，否则跟开头那行撞成同一个钟点 */
    return clockText(st.from) + ' - ' + (st.to >= 1440 ? '次日 ' : '') + clockText(st.to);
  }
  /* 兼容旧名 */
  function sceneSpan(s) { return stageSpan(s.minutes); }

  function update(s) {
    s.minutes = minutesAt(s.t);
    s.clock = ((Math.floor(s.minutes) + SCHED.dayStart) % 1440 + 1440) % 1440;
    var st = stageAt(s.minutes);
    s.stageIndex = st.index;
    s.stageId = st.id;
    s.stageName = st.name;
    s.sceneId = st.sceneId;
    s.sceneIndex = sceneIndexById(st.sceneId);
    var sc = SCENES[s.sceneIndex];
    s.sceneU = Math.max(0, Math.min(1, (s.minutes - st.from) / (st.to - st.from)));
    s.stageU = s.sceneU;
    s.lensTarget = LENS_X0 + (LENS_X1 - LENS_X0) * segU(s.minutes);
    s.theme = sc.theme;
    s.lensText = st.lens || sc.name;
    s.clockText = clockText(s.minutes);
    return s;
  }

  function initialState() {
    var s = { t: 0, playing: true, muted: true, lensX: 0.16, lensR: LENS_R, lensY: 0.5 };
    update(s);
    return s;
  }

  /* 站姿：10 × 14，脚落在 fy。抽出来是为了给地铁里“跟着球走”的主角单独烘一张小图 */
  function drawStandRaw(g, x, fy, skin, cloth, dark, accent) {
    var y = fy - 14;
    g.fillStyle = dark;   g.fillRect(x + 2, y, 6, 5);       // 头盔
    g.fillStyle = accent; g.fillRect(x + 2, y - 1, 4, 1);   // 帽檐高光
    g.fillStyle = skin;   g.fillRect(x + 3, y + 2, 4, 3);   // 脸
    g.fillStyle = dark;   g.fillRect(x + 3, y + 2, 1, 2);   // 侧脸阴影
    g.fillStyle = cloth;  g.fillRect(x + 1, y + 5, 8, 6);   // 身体
    g.fillStyle = accent; g.fillRect(x + 3, y + 7, 4, 1);   // 胸前条
    g.fillStyle = dark;   g.fillRect(x, y + 6, 1, 4);       // 臂
    g.fillStyle = dark;   g.fillRect(x + 9, y + 6, 1, 4);
    g.fillStyle = dark;   g.fillRect(x + 2, y + 11, 2, 3);  // 腿
    g.fillStyle = dark;   g.fillRect(x + 6, y + 11, 2, 3);
  }

  function drawSitRaw(g, x, fy, skin, cloth, dark, accent) {
    var y = fy - 12;
    g.fillStyle = dark;   g.fillRect(x + 2, y, 6, 5);
    g.fillStyle = accent; g.fillRect(x + 2, y - 1, 4, 1);
    g.fillStyle = skin;   g.fillRect(x + 3, y + 2, 4, 3);
    g.fillStyle = cloth;  g.fillRect(x + 1, y + 5, 8, 7);
    g.fillStyle = accent; g.fillRect(x + 3, y + 7, 4, 1);
    g.fillStyle = dark;   g.fillRect(x, y + 6, 1, 4);
    g.fillStyle = dark;   g.fillRect(x + 9, y + 6, 1, 4);
  }

  /* ---------------- 生活层：主角与动作 ---------------- */
  /* 街景绘制时把调色板顺手存下来，生活层复用，避免两份配色漂移 */
  var PAL = {};

  /* 主角脚底基准线（各场景地平线不同） */
  var ACTOR_FY = { morning: 26, metroAM: 28, office: 25, metroPM: 28, night: 26 };

  /* 每套动作的帧数，按 8fps 播 */
  var POSE_FRAMES = {
    sitBed: 6, lieBed: 6, strap: 8, walk: 8, stand: 6,
    sitType: 8, sitPhone: 8, sitStretch: 8, sitSleep: 8, sitLunch: 8, lieTurn: 6
  };

  /* 帧表：每套动作的逐帧偏移。用查表而不是正弦——1px 精度下手调才看得见差别 */
  var FT = {
    /* 敲键盘：两手在 0/1/2 三档高度反相起落（0=按下被桌面挡住，2=抬起可见） */
    type:    { L: [0, 1, 2, 1, 0, 1, 2, 1], R: [2, 1, 0, 1, 2, 1, 0, 1] },
    /* 伸腰：0→3 抬起、停两帧、再放下，8 帧一次完整伸懒腰 */
    stretch: { up: [0, 1, 2, 3, 3, 2, 1, 0] },
    /* 摸鱼：拇指上下滑、头跟着点两下，屏幕亮度两档 */
    phone:   { thumb: [0, 0, 1, 1, 0, 0, 1, 1], nod: [0, 0, 1, 1, 0, 0, 0, 0] },
    /* 犯困：呼吸起伏，Zzz 三点相位错开 */
    sleep:   { breathe: [0, 0, 0, 1, 1, 1, 1, 0] },
    /* 床上坐着：呼吸三下 + 后两帧歪头 */
    bed:     { breathe: [0, 0, 0, 1, 1, 0], tilt: [0, 0, 0, 0, 1, 1] },
    /* 躺平：只有被子起伏 */
    lie:     { breathe: [0, 0, 1, 1, 0, 0] },
    /* 车厢吊环：列车行进带来的左右晃 1px */
    strap:   { sway: [0, 0, 1, 1, 0, 0, -1, -1] },
    /* 走路：四拍步态重复两遍 */
    walk:    { step: [0, 1, 2, 1, 0, 1, 2, 1] },
    /* 吃午饭：右手抬筷子两档 + 咀嚼点头 */
    lunch:   { arm: [0, 1, 2, 2, 1, 0, 0, 1], chew: [0, 1, 0, 1, 1, 0, 1, 0] }
  };

  /* 动作带：分钟 → 当前姿势。带子由阶段表按相对位置展开，见 buildSchedule */
  function bandAt(minutes) {
    var list = SCHED.bands;
    for (var i = 0; i < list.length; i++) {
      if (minutes >= list[i].from && minutes < list[i].to) return list[i];
    }
    return list[list.length - 1];
  }

  /* 带子里的横坐标：给了 x2 就在带内线性走过去（走路带用） */
  function actorX(act, minutes) {
    if (act.follow) {
      /* 跟着球心走：主角永远在镜子中央，房间从身后滑过去 */
      var wx = Math.round(lensWorldX(minutes) - 1);
      return Math.max(act.lo, Math.min(act.hi, wx));
    }
    if (act.x2 == null) return act.x;
    var span = (act.to - act.from) || 1;
    var k = (minutes - act.from) / span;
    k = k < 0 ? 0 : k > 1 ? 1 : k;
    return act.x + (act.x2 - act.x) * k;
  }

  /* 主角像素画：10 宽，脚底落在 fy。pose 决定剪影，f 是 8fps 的帧序号 */
  function drawPose(g, x, fy, P, pose, f) {
    x = Math.round(x);
    var skin = P.skin || '#f2b183', cloth = P.cloth || '#3f6fa8';
    var dark = P.dark || '#1d1f26', acc = P.accent || '#f5d34a';
    var N = POSE_FRAMES[pose] || 2;
    var t = ((f || 0) % N + N) % N;
    function R(dx, dy, w, h, c) { g.fillStyle = c; g.fillRect(x + dx, fy + dy, w, h); }

    /* ---- 站姿系列：站 / 抓吊环 / 走 ---- */
    if (pose === 'strap' || pose === 'stand' || pose === 'walk') {
      var y0 = -14;
      var sway = (pose === 'strap') ? FT.strap.sway[t] : 0;
      var step = (pose === 'walk') ? FT.walk.step[t] : 0;
      var bobY = (pose === 'walk' && step === 2) ? -1 : 0;    /* 迈步时整个人抬一格 */
      var armL = 0, armR = 0;
      if (pose === 'walk') { armL = step === 1 ? 1 : 0; armR = step === 2 ? 1 : 0; }

      R(2 + sway, y0 + bobY, 6, 5, dark);           /* 头发 */
      R(2 + sway, y0 - 1 + bobY, 4, 1, acc);        /* 帽檐 */
      R(3 + sway, y0 + 2 + bobY, 4, 3, skin);       /* 脸 */
      R(6 + sway, y0 + 3 + bobY, 1, 1, dark);       /* 眼 */
      R(1, y0 + 5 + bobY, 8, 6, cloth);             /* 上身 */
      R(3, y0 + 7 + bobY, 4, 1, acc);               /* 胸前条 */

      if (pose === 'strap') {
        R(8 + sway, y0 + 1 + bobY, 1, 5, cloth);    /* 上举抓吊环 */
        R(8 + sway, y0 - 2 + bobY, 2, 2, skin);
        R(0 + sway, y0 + 6 + bobY, 1, 4, dark);
      } else if (pose === 'walk') {
        R(0, y0 + 6 + bobY + armL, 1, 4, dark);     /* 手臂前后摆 */
        R(9, y0 + 6 + bobY + armR, 1, 4, dark);
      } else {
        R(0, y0 + 6 + bobY, 1, 4, dark);
        R(9, y0 + 6 + bobY, 1, 4, dark);
      }

      /* 腿：walk 用两档长短交替走出步幅 */
      var legL = (pose === 'walk' && step === 1) ? 1 : 0;
      var legR = (pose === 'walk' && step === 2) ? 1 : 0;
      R(2, y0 + 11 + bobY, 2, 3 - legL, dark);
      R(6, y0 + 11 + bobY, 2, 3 - legR, dark);
      return;
    }

    /* ---- 躺姿：只有头露出被子 ---- */
    if (pose === 'lieBed') {
      var lb = FT.lie.breathe[t];
      R(-1, -12 + lb, 7, 5, dark);                  /* 头枕在枕头上 */
      R(0, -10 + lb, 4, 3, skin);
      R(3, -9 + lb, 1, 1, dark);                    /* 闭着的眼 */
      R(4, -6, 6, 3, cloth);                        /* 肩膀露在被外 */
      return;
    }

    /* ---- 侧躺：翻了个身，一只手搭在被子外 ---- */
    if (pose === 'lieTurn') {
      var tb = FT.lie.breathe[t];
      R(-2, -13 + tb, 7, 5, dark);                  /* 头侧过去了 */
      R(-1, -11 + tb, 4, 3, skin);
      R(2, -10 + tb, 1, 1, dark);                   /* 闭着的眼 */
      R(3, -7, 7, 3, cloth);                        /* 肩膀 */
      R(5, -6, 3, 1, skin);                         /* 手搭在被子外 */
      return;
    }

    /* ---- 坐姿系列 ---- */
    var hd = (pose === 'sitSleep') ? 4 : 0;
    var hx = (pose === 'sitSleep') ? 1 : 0;
    if (pose === 'sitBed') hd += FT.bed.breathe[t];
    if (pose === 'sitSleep') hd += FT.sleep.breathe[t];
    if (pose === 'sitStretch' && FT.stretch.up[t] >= 2) hd -= 1;   /* 伸腰时头跟着抬 */
    if (pose === 'sitPhone') hd += FT.phone.nod[t];
    if (pose === 'sitLunch') hd += FT.lunch.chew[t];
    if (pose === 'sitBed') hx += (FT.bed.tilt[t] ? 1 : 0);

    R(2 + hx, -12 + hd, 6, 4, dark);                /* 头发 */
    R(2 + hx, -13 + hd, 4, 1, acc);                 /* 帽檐 */
    R(3 + hx, -10 + hd, 4, 3, skin);                /* 脸 */
    R(6 + hx, -9 + hd, 1, 1, dark);                 /* 眼 */
    R(1, -7, 8, 7, cloth);                          /* 上身 */
    R(3, -5, 4, 1, acc);                            /* 胸前条 */
    R(1, 0, 8, 1, dark);                            /* 大腿线 */

    if (pose === 'sitType') {
      /* 手臂在身侧；两只手由 LIFE_PROPS.office 画在桌沿之上（否则糊在胸口） */
      R(0, -7, 1, 4, dark);
      R(9, -7, 1, 4, dark);
    } else if (pose === 'sitPhone') {
      R(0, -7, 1, 4, dark);                         /* 左手垂着 */
      R(9, -10, 1, 7, dark);                        /* 右上臂抬起 */
      R(7, -11 - FT.phone.thumb[t], 2, 1, skin);    /* 拇指上下滑 */
      R(5, -13, 2, 4, dark);                        /* 手机举在脸侧 */
      R(5, -13, 2, 1, (t < 4) ? 'rgba(255,255,255,0.72)' : 'rgba(255,255,255,0.32)');
    } else if (pose === 'sitSleep') {
      R(0, -5, 1, 2, dark);
      R(9, -4, 1, 3, dark);
      R(1, -4, 8, 1, dark);                         /* 两臂叠在桌面 */
      R(5, -4, 3, 1, skin);
      for (var i = 0; i < 3; i++) {                 /* Zzz：三点相位错开往上飘 */
        var ph = (t + i * 2.7) % 8;
        var zy = -13 - Math.floor(ph / 2);
        R(8 + (i & 1), zy - i, 1, 1, 'rgba(255,255,255,' + (0.5 - i * 0.12).toFixed(2) + ')');
      }
    } else if (pose === 'sitLunch') {               /* 午饭：左手扶饭盒，右手抬筷子往嘴里送 */
      var la = FT.lunch.arm[t];
      R(0, -6, 1, 3, dark);
      R(9, -6, 1, 3, dark);
      R(2, -6, 6, 2, '#efe6d2');                    /* 饭盒 */
      R(2, -4, 6, 1, '#cbbfa6');
      R(3, -7, 4, 1, '#e9d9b6');                    /* 米饭 */
      R(4, -7, 1, 1, '#c9622f');                    /* 菜 */
      R(1, -5, 1, 1, skin);                         /* 左手托着 */
      R(8, -6 - la, 1, 2, skin);                    /* 右手（抬起来） */
      R(6, -8 - la, 1, 3 + la, dark);               /* 筷子 */
      R(6, -9 - la, 1, 1, '#d8c9a8');
    } else if (pose === 'sitStretch') {
      var up = FT.stretch.up[t];                    /* 0→3→0 一次完整伸懒腰 */
      R(0, -13 - up, 1, 7, dark);
      R(9, -13 - up, 1, 7, dark);
      R(0, -14 - up, 2, 1, skin);
      R(8, -14 - up, 2, 1, skin);
    } else {                                        /* sitBed：安静坐着，只有呼吸和歪头 */
      R(0, -6, 1, 4, dark);
      R(9, -6, 1, 4, dark);
    }
  }

  /* 身后层：要在主角背后画的随身陈设（椅子）。世界坐标，与街景同画布 */
  var LIFE_BACK = {
    office: function (g, P, act, ax) {
      var px = Math.round(ax) - 3;
      g.fillStyle = '#4a4f57'; g.fillRect(px, 23, 14, 4);
      g.fillStyle = '#5d636c'; g.fillRect(px, 23, 14, 1);
    }
  };

  /* 生活层附加物：被子、影子、桌面小物（世界坐标，与街景同画布） */
  var LIFE_PROPS = {
    /* 被子跟着人走，并跟着呼吸起伏一格 */
    morning: function (g, P, act, ax, f) {
      var bx = Math.round(ax) - 4;
      var br = FT.bed.breathe[((f || 0) % 6 + 6) % 6] ? 1 : 0;
      g.fillStyle = P.blanket;   g.fillRect(bx, 23 - br, 10, 3 + br);
      g.fillStyle = '#a8c6d6';   g.fillRect(bx, 23 - br, 10, 1);
      g.fillStyle = '#6a8fa5';   g.fillRect(bx, 26, 10, 1);
    },
    night: function (g, P, act, ax, f) {
      var lying = (act.pose === 'lieBed' || act.pose === 'lieTurn');
      var bx = Math.round(ax) - (lying ? 2 : 5);
      var bw = lying ? 18 : 10;
      var br = lying ? (FT.lie.breathe[((f || 0) % 6 + 6) % 6] ? 1 : 0) : 0;
      g.fillStyle = P.sheet;     g.fillRect(bx, 21 - br, bw, 5 + br);
      g.fillStyle = P.inner;     g.fillRect(bx, 21 - br, bw, 1);
      g.fillStyle = '#3a3b46';   g.fillRect(bx, 26, bw, 1);
      if (lying) {               /* 被子下的身体起伏 */
        g.fillStyle = P.pillow;  g.fillRect(bx + 5, 20 - br, 10, 2);
      }
    },
    metroAM: function (g, P, act, ax) { g.fillStyle = '#3a4149'; g.fillRect(Math.round(ax) - 4, 27, 8, 1); },
    metroPM: function (g, P, act, ax) { g.fillStyle = '#0e1015'; g.fillRect(Math.round(ax) - 4, 27, 8, 1); },
    office: function (g, P, act, ax, f) {
      /* 桌面重新压一层到主角身上：街景那一层在 sprite 下面，不压就"浮在过道里"。
         走路时人在过道（不在桌前），不压。 */
      if (act.pose === 'walk') return;
      var px = Math.round(ax);
      g.fillStyle = P.desk;    g.fillRect(px - 7, 22, 22, 3);
      g.fillStyle = P.deskTop; g.fillRect(px - 7, 22, 22, 1);
      g.fillStyle = '#f1e6d2'; g.fillRect(px - 7, 20, 2, 1);   /* 便签 */

      /* 敲键盘的两只手压在桌沿之上：0 档埋到桌面以下（看不见），2 档抬到桌沿以上 */
      if (act.pose === 'sitType') {
        var k = ((f || 0) % 8 + 8) % 8;
        var hl = FT.type.L[k], hr = FT.type.R[k];
        if (hl > 0) { g.fillStyle = P.skin; g.fillRect(px + 1, 22 - hl, 2, 1); }
        if (hr > 0) { g.fillStyle = P.skin; g.fillRect(px + 7, 22 - hr, 2, 1); }
      }
    }
  };

  /* ---------------- 场景绘制工具箱 ---------------- */
  function kit(g) {
    var k = {
      g: g,
      fill: function (x, y, w, h, c) { g.fillStyle = c; g.fillRect(x, y, w, h); },
      px: function (x, y, c) { g.fillStyle = c; g.fillRect(x, y, 1, 1); },
      /* 棋盘格抖色：像素画的"纹理"来源，色差要小，远看才是质地不是噪点 */
      dith: function (x, y, w, h, c1, c2, o) {
        o = o || 0;
        for (var j = 0; j < h; j++) {
          for (var i = 0; i < w; i++) {
            g.fillStyle = ((i + j + o) & 1) ? c1 : c2;
            g.fillRect(x + i, y + j, 1, 1);
          }
        }
      },
      /* 稀疏点：只在局部撒，不要铺满 */
      spots: function (x, y, w, h, c, sx, sy, ox) {
        sx = sx || 5; sy = sy || 4; ox = ox || 0;
        g.fillStyle = c;
        for (var j = 0; j < h; j += sy) {
          for (var i = 0; i < w; i += sx) {
            g.fillRect(x + i + ((j / sy + ox) % 2) * 2, y + j, 1, 1);
          }
        }
      },
      /* 木地板：横向板线 + 稀疏亮点，别用棋盘格（会像沥青） */
      floorBoards: function (x, y, w, h, c, cLine, cHi, step) {
        step = step || 4;
        g.fillStyle = c; g.fillRect(x, y, w, h);
        g.fillStyle = cLine;
        for (var j = step; j < h; j += step) g.fillRect(x, y + j, w, 1);
        g.fillStyle = cHi;
        for (var q = 0; q < w * h / 26; q++) {
          g.fillRect(x + ((q * 37) % w), y + 1 + ((q * 13) % (h - 1)), 1, 1);
        }
        /* 竖向板缝 */
        g.fillStyle = cLine;
        for (var i = 6; i < w; i += 17) g.fillRect(x + i, y, 1, h);
      },
      /* 3×5 像素字 */
      text3: function (str, x, y, c, scale, glow) {
        scale = scale || 1;
        var draw = function (col, dx, dy) {
          g.fillStyle = col;
          for (var n = 0; n < str.length; n++) {
            var rows = FONT3[str[n]] || FONT3[' '];
            for (var r = 0; r < rows.length; r++) {
              for (var q = 0; q < 3; q++) {
                if (rows[r][q] === '1') {
                  g.fillRect(x + (n * 4 + q) * scale + dx, y + r * scale + dy, scale, scale);
                }
              }
            }
          }
        };
        if (glow) { g.globalAlpha = 0.22; draw(glow, -2, 0); draw(glow, 2, 0); g.globalAlpha = 1; }
        draw(c, 0, 0);
      },
      /* 站姿人物 10×14，脚落在 fy */
      person: function (px, fy, skin, cloth, dark, accent) {
        drawStandRaw(g, Math.round(px - 5), fy, skin, cloth, dark, accent);
      },
      /* 坐/躺人物：只有上半身，下半身交给被子/桌面 */
      personSit: function (px, fy, skin, cloth, dark, accent) {
        drawSitRaw(g, Math.round(px - 5), fy, skin, cloth, dark, accent);
      }
    };
    return k;
  }

  var FONT3 = {
    '0': ['111', '101', '101', '101', '111'],
    '1': ['010', '110', '010', '010', '111'],
    '2': ['111', '001', '111', '100', '111'],
    '3': ['111', '001', '111', '001', '111'],
    '4': ['101', '101', '111', '001', '001'],
    '5': ['111', '100', '111', '001', '111'],
    '6': ['111', '100', '111', '101', '111'],
    '7': ['111', '001', '010', '010', '010'],
    '8': ['111', '101', '111', '101', '111'],
    '9': ['111', '101', '111', '001', '111'],
    'M': ['101', '111', '111', '101', '101'],
    'F': ['111', '100', '111', '100', '100'],
    'S': ['111', '100', '111', '001', '111'],
    ' ': ['000', '000', '000', '000', '000']
  };

  var PAINT = {};

  /* ============ 1 · 公寓晨光 ============ */
  PAINT.morning = function (g, k) {
    var P = {
      wall: '#ece3cf', wallD: '#e5dcc7',
      floorC: '#a08a68', floorD: '#8d7854', floorHi: '#b6a17c', skirt: '#8f7a58',
      door: '#4e4030', doorHi: '#63523c', doorF: '#2e261c',
      frame: '#3a332a', sky: '#f4fbfd', sky2: '#dceef6',
      bld: '#b9cdd6', bldD: '#9db4be', sill: '#d8cdb4',
      bed: '#fbf7ec', blanket: '#8fb2c7', blanketD: '#7398ae', pillow: '#ffffff',
      wood: '#8b7050', woodD: '#6b5638', case: '#26272b',
      screen: '#7fb3c6', skin: '#f2b183', cloth: '#3f6fa8',
      dark: '#1d1f26', accent: '#f5d34a', plant: '#4d7a48', warm: '#e8a34a'
    };
    /* 墙 */
    k.fill(0, 0, LW, 26, P.wall);
    k.dith(0, 0, LW, 26, P.wall, P.wallD, 0);

    /* 地板：横板线，不要棋盘格 */
    k.floorBoards(0, 28, LW, 12, P.floorC, P.floorD, P.floorHi, 4);
    k.fill(0, 28, LW, 1, P.skirt);
    k.fill(0, 27, LW, 1, '#b9a880');

    /* 窗 */
    k.fill(57, 3, 40, 17, P.frame);
    var sg = g.createLinearGradient(0, 4, 0, 19);
    sg.addColorStop(0, '#cfe6f4');
    sg.addColorStop(0.55, '#e6f4fa');
    sg.addColorStop(1, '#fbfdfe');
    g.fillStyle = sg; g.fillRect(58, 4, 38, 15);
    k.fill(59, 13, 6, 6, P.bldD);
    k.fill(66, 11, 7, 8, P.bld);
    k.fill(74, 14, 8, 5, P.bldD);
    k.fill(83, 12, 6, 7, P.bld);
    k.fill(90, 14, 5, 5, P.bldD);
    /* 楼上的小窗格 */
    g.fillStyle = 'rgba(255,255,255,0.55)';
    g.fillRect(67, 12, 1, 1); g.fillRect(69, 14, 1, 1); g.fillRect(84, 13, 1, 1);
    g.fillRect(86, 15, 1, 1); g.fillRect(76, 15, 1, 1); g.fillRect(60, 14, 1, 1);
    k.fill(77, 4, 1, 15, P.frame);
    k.fill(58, 10, 38, 1, P.frame);
    k.fill(56, 19, 42, 2, P.sill);
    k.fill(56, 19, 42, 1, '#e6dcc2');
    /* 窗台绿植 */
    k.fill(60, 17, 3, 2, '#8a7458');
    k.fill(59, 15, 5, 3, P.plant);

    /* 门 */
    k.fill(41, 5, 13, 21, P.doorF);
    k.fill(42, 6, 11, 20, P.door);
    g.fillStyle = P.doorHi;
    g.fillRect(43, 8, 9, 1); g.fillRect(43, 12, 9, 1);
    k.fill(51, 15, 1, 3, P.accent);

    /* 床 */
    k.fill(1, 10, 2, 17, '#a9997c');
    k.fill(1, 10, 33, 2, '#bcb096');
    k.fill(1, 12, 33, 1, '#9c8b70');
    k.fill(3, 17, 31, 11, P.bed);
    k.fill(3, 17, 31, 1, '#ffffff');
    k.fill(3, 27, 31, 1, '#b6a88a');
    k.fill(3, 21, 31, 6, P.blanket);
    g.fillStyle = P.blanketD;
    for (var f = 6; f < 33; f += 7) g.fillRect(f, 22, 1, 5);
    k.fill(3, 21, 31, 2, '#a8c6d6');
    k.fill(3, 20, 31, 1, '#f8f2e2');
    k.fill(3, 26, 31, 1, '#6a8fa5');
    k.fill(4, 17, 8, 4, P.pillow);
    k.fill(4, 20, 8, 1, '#b7cfe0');
    k.fill(1, 26, 34, 1, '#c9bda1');

    /* 人：坐起在床上（主角在生活层绘制，这里只留静态陈设） */
    k.fill(16, 21, 10, 5, P.blanket);
    k.fill(16, 21, 10, 2, '#a8c6d6');
    k.fill(16, 26, 10, 1, '#6a8fa5');

    /* 床头柜 + 暖光台灯（镜内镜外的主要色差来源） */
    k.fill(35, 20, 5, 7, P.woodD);
    k.fill(35, 20, 5, 1, '#7d6748');
    k.fill(37, 19, 1, 1, '#a08a68');
    k.fill(36, 17, 3, 2, P.warm);
    k.fill(36, 16, 4, 1, '#c98a3e');

    /* 挂画 */
    k.fill(101, 5, 9, 8, P.frame);
    k.fill(102, 6, 7, 6, '#c9d8c6');
    k.fill(103, 8, 3, 3, '#8fae8a');
    k.fill(106, 7, 2, 2, P.warm);

    /* 书桌 + 显示器 + 立柜 */
    k.fill(108, 21, 28, 2, P.wood);
    k.fill(108, 21, 28, 1, '#a3865f');
    k.fill(109, 23, 2, 3, P.woodD);
    k.fill(133, 23, 2, 3, P.woodD);
    k.fill(112, 10, 15, 11, P.case);
    k.fill(113, 11, 13, 9, P.screen);
    k.fill(113, 11, 13, 1, '#b6d6dd');
    g.fillStyle = '#5b8b9c';
    g.fillRect(115, 15, 5, 1); g.fillRect(115, 17, 8, 1);
    k.fill(118, 21, 3, 1, P.case);
    /* 杯子 */
    k.fill(129, 19, 2, 2, P.warm);
    k.fill(131, 19, 1, 1, P.warm);
    /* 靠墙矮柜 */
    k.fill(136, 14, 0, 0, P.woodD);
    /* 门口地毯 */
    k.fill(44, 30, 12, 3, '#8d7c60');

    /* 窗光：只在窗口附近柔化一层，别把整间屋子洗白 */
    var wg = g.createRadialGradient(77, 11, 2, 77, 11, 46);
    wg.addColorStop(0, 'rgba(255,248,224,0.30)');
    wg.addColorStop(0.5, 'rgba(255,244,210,0.10)');
    wg.addColorStop(1, 'rgba(255,244,210,0)');
    g.fillStyle = wg;
    g.globalCompositeOperation = 'lighter';
    g.fillRect(30, 0, 106, 40);
    g.globalCompositeOperation = 'source-over';
    PAL.morning = P;
  };

  /* ============ 2 / 4 · 地铁车厢 ============ */
  function paintMetro(g, k, night, personX) {
    var P = night ? {
      ceil: '#2d323a', ceilD: '#262b33', led: '#e6eeff',
      wall: '#20242c', wallD: '#1a1d24', band: '#2a2f38',
      frame: '#3d434c', glass: '#12181f', glassHi: '#222b35',
      label: '#c9d2dc', handle: '#8d949d',
      floorC: '#20242a', floorD: '#191d22', floorHi: '#2b2f37', strip: '#7d6a3c',
      poster: '#b07a4a', posterHi: '#eddcc4',
      star: '#d5e2ff',
      skin: '#c9926c', cloth: '#2c5688', dark: '#59636e', accent: '#e2bd4e'
    } : {
      ceil: '#ccd1d7', ceilD: '#c2c7ce', led: '#fdfefe',
      wall: '#b3b9c1', wallD: '#a7adb5', band: '#8d949d',
      frame: '#7c838c', glass: '#2f3945', glassHi: '#4d5867',
      label: '#eef2f5', handle: '#d8dde2',
      floorC: '#787c81', floorD: '#6b6f74', floorHi: '#8b8f94', strip: '#b79a52',
      poster: '#e3d3bb', posterHi: '#a9744a',
      star: '#ffffff',
      skin: '#f2b183', cloth: '#3f6fa8', dark: '#1d1f26', accent: '#f5d34a'
    };

    /* 顶 */
    k.fill(0, 0, LW, 6, P.ceil);
    k.dith(0, 0, LW, 6, P.ceil, P.ceilD, 0);
    g.fillStyle = P.led;
    for (var x = 5; x < LW - 3; x += 7) g.fillRect(x, 2, 5, 2);

    /* 墙 */
    k.fill(0, 6, LW, 22, P.wall);
    k.dith(0, 6, LW, 22, P.wall, P.wallD, 1);
    k.fill(0, 6, LW, 1, P.band);

    /* 车门 / 车窗 */
    var panels = [[4, 36], [44, 48], [96, 36]];
    for (var p = 0; p < panels.length; p++) {
      var px = panels[p][0], pw = panels[p][1];
      var isWindow = (p === 1);
      k.fill(px, 8, pw, 20, P.frame);
      k.fill(px + 1, 9, pw - 2, 18, P.glass);
      g.globalAlpha = 0.5;
      for (var q2 = 0; q2 < 4; q2++) {
        g.fillStyle = P.glassHi;
        g.fillRect(px + 2 + q2 * 2, 10 + q2 * 3, pw - 4 - q2 * 4, 1);
      }
      g.globalAlpha = 1;
      if (night) {
        g.fillStyle = P.star;
        for (var t = 0; t < 18; t++) {
          g.fillRect(px + 2 + ((t * 7) % (pw - 4)), 10 + ((t * 5) % 14), 1, 1);
        }
      }
      if (isWindow) {
        /* 车窗广告：暗场里唯一的暖色块 */
        k.fill(px + 3, 9, 24, 3, P.poster);
        k.fill(px + 4, 10, 5, 1, P.posterHi);
        k.fill(px + 12, 10, 3, 1, P.posterHi);
        k.fill(px + 20, 10, 4, 1, P.posterHi);
      }
      g.fillStyle = night ? '#0d1218' : '#5b6878';
      g.fillRect(px + (pw >> 1), 9, 1, 18);
      g.globalAlpha = 0.35;
      g.fillRect(px + 3, 9, 1, 18);
      g.globalAlpha = 1;
      k.fill(px + (pw >> 1) - 6, 16, 12, 1, P.label);
      k.fill(px + (pw >> 1) - 4, 17, 8, 1, P.label);
    }

    /* 吊环 + 立柱 */
    g.fillStyle = P.handle;
    for (var r = 0; r < 4; r++) {
      var rx = 50 + r * 10;
      g.fillRect(rx, 6, 1, 3);
      g.fillRect(rx - 1, 9, 4, 2);
    }
    k.fill(41, 8, 2, 20, P.frame);
    k.fill(93, 8, 2, 20, P.frame);

    /* 地板 */
    k.floorBoards(0, 28, LW, 12, P.floorC, P.floorD, P.floorHi, 5);
    k.fill(0, 27, LW, 1, P.band);
    k.fill(0, 31, LW, 1, P.strip);

    /* 主角：站在“这个时刻球会路过的地方”（生活层绘制） */
    PAL[night ? 'metroPM' : 'metroAM'] = P;
  }
  PAINT.metroAM = function (g, k) { paintMetro(g, k, false, 25); };
  PAINT.metroPM = function (g, k) { paintMetro(g, k, true, 71); };

  /* ============ 3 · 办公室日光 ============ */
  PAINT.office = function (g, k) {
    var P = {
      wall: '#efe9dc', wallD: '#e8e1d2',
      floorC: '#a49d8e', floorD: '#948d7e', floorHi: '#b9b2a2', skirt: '#847d6f',
      wframe: '#3a352d', glass: '#d7e9ed', glassTop: '#e6f2f4',
      bld: '#83999f', bldD: '#6b8087',
      desk: '#b79c7c', deskTop: '#cfb595', deskLeg: '#6a5942',
      case: '#26272b', screen: '#84b0bd',
      plant: '#4d7a48', plantD: '#3a5f37', pot: '#8a7458',
      skin: '#f2b183', cloth: '#3f6fa8', dark: '#1d1f26', accent: '#f5d34a',
      mug: '#d97a3a', note: '#d8604a'
    };
    k.fill(0, 0, LW, 27, P.wall);
    k.dith(0, 0, LW, 27, P.wall, P.wallD, 0);

    /* 背景窗带 */
    for (var w = 0; w < 3; w++) {
      var wx = 4 + w * 45;
      k.fill(wx, 3, 39, 13, P.wframe);
      k.fill(wx + 1, 4, 37, 11, P.glass);
      k.fill(wx + 1, 4, 37, 3, P.glassTop);
      k.fill(wx + 3, 9, 7, 6, P.bld);
      k.fill(wx + 12, 7, 6, 8, P.bld);
      k.fill(wx + 21, 10, 8, 5, P.bldD);
      k.fill(wx + 31, 8, 6, 7, P.bld);
      k.fill(wx + 19, 4, 1, 11, P.wframe);
      k.fill(wx, 16, 39, 1, P.wframe);
    }

    /* 地板 */
    k.floorBoards(0, 27, LW, 13, P.floorC, P.floorD, P.floorHi, 4);
    k.fill(0, 27, LW, 1, P.skirt);

    /* 工位：一排桌子 + 显示器 */
    k.fill(6, 22, 124, 2, P.desk);
    k.fill(6, 22, 124, 1, P.deskTop);
    for (var d = 0; d < 5; d++) {
      var dx = 10 + d * 25;
      k.fill(dx, 24, 1, 3, P.deskLeg);
      k.fill(dx + 21, 24, 1, 3, P.deskLeg);
      k.fill(dx, 12, 17, 10, P.case);
      k.fill(dx + 1, 13, 15, 8, P.screen);
      k.fill(dx + 1, 13, 15, 1, '#b6d6dd');
      g.fillStyle = '#5d8794';
      g.fillRect(dx + 3, 16, 4, 1);
      g.fillRect(dx + 3, 18, 8, 1);
      k.fill(dx + 7, 22, 3, 1, P.case);
      if (d === 1) k.fill(dx + 14, 14, 2, 2, P.note);   /* 便签 */
      if (d === 3) { k.fill(dx + 17, 20, 2, 2, P.mug); k.fill(dx + 19, 20, 1, 1, P.mug); }
      if (d < 4) k.fill(dx + 22, 11, 1, 12, '#8f887a');
    }

    /* 绿植 */
    k.fill(1, 23, 5, 4, P.pot);
    k.fill(0, 17, 7, 7, P.plant);
    k.fill(1, 15, 5, 3, P.plantD);
    k.fill(130, 23, 5, 4, P.pot);
    k.fill(129, 17, 7, 7, P.plant);
    k.fill(131, 15, 4, 3, P.plantD);

    /* 椅子跟着人走，画在 LIFE_BACK.office */
    PAL.office = P;
  };

  /* ============ 5 · 跨夜梦境 ============ */
  PAINT.night = function (g, k) {
    var P = {
      wall: '#2e303a', wallD: '#272932',
      floorC: '#24262e', floorD: '#1d1f26', floorHi: '#31333d', skirt: '#2b2d35',
      lampPole: '#3a3b44', lampShade: '#4a4b56',
      bed: '#3a3c47', sheet: '#454754', inner: '#34363f',
      pillow: '#545662', wood: '#3a3c45', case: '#2b2d34',
      screen: '#466c86', star: '#dfe7ff', neon: '#e9e3c6'
    };
    k.fill(0, 0, LW, 26, P.wall);
    k.dith(0, 0, LW, 26, P.wall, P.wallD, 0);

    /* 地板 */
    k.floorBoards(0, 26, LW, 14, P.floorC, P.floorD, P.floorHi, 4);
    k.fill(0, 26, LW, 1, P.skirt);

    /* 左端落地灯：胶囊左圆头处的那团暖光 */
    k.fill(3, 20, 1, 7, P.lampPole);
    k.fill(1, 21, 6, 1, P.lampPole);
    k.fill(2, 10, 5, 3, P.lampShade);
    var lg = g.createRadialGradient(4, 12, 0, 4, 12, 10);
    lg.addColorStop(0, 'rgba(255,246,214,0.92)');
    lg.addColorStop(0.34, 'rgba(255,238,186,0.42)');
    lg.addColorStop(1, 'rgba(255,238,186,0)');
    g.fillStyle = lg; g.fillRect(0, 2, 18, 24);
    k.fill(3, 13, 3, 1, '#fffdf4');

    /* 玄关：第二幕开头那几秒镜头正好停在这儿——鞋柜、挂着的外套、换下的拖鞋 */
    k.fill(10, 19, 14, 7, '#4b4d59');
    k.fill(10, 19, 14, 1, '#5b5d6a');
    k.fill(16, 20, 1, 6, '#2a2b33');
    k.fill(12, 21, 2, 1, P.lampPole);
    k.fill(17, 21, 2, 1, P.lampPole);
    k.fill(10, 26, 14, 1, '#1b1c23');
    k.fill(24, 9, 1, 1, '#5b5d68');           /* 挂钩 */
    k.fill(22, 10, 5, 8, '#4d5568');          /* 外套 */
    k.fill(22, 10, 5, 1, '#5a6276');
    k.fill(24, 12, 1, 1, '#6a7488');
    k.fill(18, 27, 3, 1, '#5a5d69');          /* 拖鞋 */
    k.fill(22, 27, 3, 1, '#5a5d69');
    k.fill(18, 26, 1, 1, '#666a76');
    k.fill(22, 26, 1, 1, '#666a76');
    var eg = g.createRadialGradient(19, 12, 0, 19, 12, 11);
    eg.addColorStop(0, 'rgba(255,214,150,0.20)');
    eg.addColorStop(1, 'rgba(255,214,150,0)');
    g.fillStyle = eg; g.fillRect(6, 0, 28, 26);
    k.fill(18, 7, 3, 1, '#6a6157');           /* 门口那盏小灯 */

    /* 窗：夜里的月亮归它（位置在球第二幕前半程会扫过的地方） */
    k.fill(28, 4, 22, 17, '#4a4d59');
    k.fill(29, 5, 20, 15, '#10131a');
    g.fillStyle = P.star;
    for (var i = 0; i < 13; i++) g.fillRect(30 + ((i * 11) % 18), 6 + ((i * 7) % 13), 1, 1);
    k.fill(29, 5, 1, 15, '#4a4d59');          /* 竖向窗框 */
    k.fill(39, 5, 1, 15, '#4a4d59');
    k.fill(29, 12, 20, 1, '#4a4d59');
    k.fill(27, 20, 24, 1, '#5b5e6b');         /* 窗台 */

    /* 床：52–94，站位 68（第二幕中点）正好压在中间偏枕头那头 */
    k.fill(52, 12, 2, 14, '#3d3e48');
    k.fill(52, 12, 42, 1, '#474854');
    k.fill(54, 16, 38, 11, P.bed);
    k.fill(54, 18, 38, 8, P.sheet);
    k.dith(54, 18, 38, 8, P.sheet, P.inner, 1);
    k.fill(55, 15, 11, 4, P.pillow);
    k.fill(52, 26, 42, 1, '#3d3e48');
    k.fill(72, 18, 9, 5, P.sheet);
    k.fill(72, 18, 9, 1, '#3a3b46');

    /* 桌 + 显示器 + 墙上的霓虹 */
    k.fill(96, 20, 26, 2, P.wood);
    k.fill(97, 22, 1, 4, '#262730');
    k.fill(120, 22, 1, 4, '#262730');
    k.fill(100, 12, 12, 8, P.case);
    k.fill(101, 13, 10, 6, '#1d2027');            /* 屏幕熄了，只留一点反光 */
    g.fillStyle = 'rgba(150,180,210,0.16)';
    g.fillRect(102, 14, 5, 1); g.fillRect(102, 18, 8, 1);
    k.fill(104, 20, 4, 1, P.case);
    k.text3('5MF', 110, 8, P.neon, 1, 'rgba(233,227,198,0.45)');

    /* 地毯 */
    k.fill(8, 30, 26, 4, '#23242c');
    PAL.night = P;
  };

  /* ---------------- 变体：褪色 / 鲜活 ---------------- */
  function clamp255(v) { return v < 0 ? 0 : v > 255 ? 255 : v; }

  function makeVariants(colorCanvas, makeCanvas, ctxOf, tone) {
    tone = tone == null ? 1 : tone;
    var src = ctxOf(colorCanvas).getImageData(0, 0, LW, LH).data;
    var gray = makeCanvas(LW, LH), grayCtx = ctxOf(gray);
    var gi = grayCtx.createImageData(LW, LH);
    var vivid = makeCanvas(LW, LH), vividCtx = ctxOf(vivid);
    var vi = vividCtx.createImageData(LW, LH);
    for (var i = 0; i < src.length; i += 4) {
      var r = src[i], g = src[i + 1], b = src[i + 2], a = src[i + 3];
      var l = 0.299 * r + 0.587 * g + 0.114 * b;
      /* 褪色：90% 亮度 + 10% 原色 ≈ 饱和度 0.10 */
      gi.data[i] = l * 0.86 + r * 0.14;
      gi.data[i + 1] = l * 0.86 + g * 0.14;
      gi.data[i + 2] = l * 0.86 + b * 0.14;
      gi.data[i + 3] = a;
      /* 鲜活：饱和度 ×1.28，略暖 */
      var K = 1.40;
      vi.data[i] = clamp255(l + (r - l) * K + 6);
      vi.data[i + 1] = clamp255(l + (g - l) * K + 2);
      vi.data[i + 2] = clamp255(l + (b - l) * K - 3);
      vi.data[i + 3] = a;
    }
    grayCtx.putImageData(gi, 0, 0);
    vividCtx.putImageData(vi, 0, 0);
    return { gray: gray, vivid: vivid };
  }

  /* ---------------- 色散环 ---------------- */
  function buildRing(r, makeCanvas, ctxOf) {
    var pad = Math.max(8, r * 0.24);
    var S = Math.ceil((r + pad) * 2);
    var c = makeCanvas(S, S);
    var g = ctxOf(c);
    var cc = S / 2;
    var layers = [
      { rr: r - r * 0.026, w: r * 0.042, hue: 0 },
      { rr: r + r * 0.010, w: r * 0.030, hue: 120 },
      { rr: r + r * 0.036, w: r * 0.019, hue: 240 }
    ];
    g.globalCompositeOperation = 'lighter';
    var N = 96;
    for (var li = 0; li < layers.length; li++) {
      var L = layers[li];
      for (var i = 0; i < N; i++) {
        var a0 = (i / N) * Math.PI * 2;
        var a1 = ((i + 1) / N) * Math.PI * 2 + 0.012;
        var mid = (a0 + a1) / 2;
        var hue = ((mid * 180 / Math.PI) * 3 + L.hue) % 360;
        var mod = 0.55 + 0.45 * Math.cos(mid + Math.PI / 4);   /* 右上最亮 */
        var wob = Math.sin(mid * 7) * r * 0.014;
        g.strokeStyle = 'hsla(' + hue.toFixed(0) + ',95%,66%,' + (0.11 + 0.62 * Math.max(0, mod)).toFixed(3) + ')';
        g.lineWidth = L.w;
        g.beginPath();
        g.arc(cc, cc, L.rr + wob, a0, a1);
        g.stroke();
      }
    }
    /* 右侧镜面高光 */
    g.strokeStyle = 'rgba(255,255,255,0.60)';
    g.lineWidth = r * 0.022;
    g.beginPath();
    g.arc(cc, cc, r + r * 0.006, -Math.PI * 0.44, -Math.PI * 0.10);
    g.stroke();
    return { img: c, size: S };
  }

  /* ---------------- 渲染器 ---------------- */
  function createRenderer(opts) {
    opts = opts || {};
    var makeCanvas = opts.makeCanvas;
    if (!makeCanvas) throw new Error('createRenderer 需要 makeCanvas');
    function ctxOf(c) { return c.getContext('2d'); }

    var cache = {};
    var ring = null;
    var lifeCache = {};   /* scene|pose|x|frame → 生活层 sprite（透明底） */
    var lifeState = { key: '', pose: '', ax: 0, prev: null, switchClock: 0 };  /* 动作交叉淡化用 */

    function ensure(scene) {
      if (cache[scene.id]) return cache[scene.id];
      var color = makeCanvas(LW, LH);
      var g = ctxOf(color);
      g.imageSmoothingEnabled = false;
      PAINT[scene.id](g, kit(g));
      var tone = scene.theme === 'light' ? 0.87 : (scene.theme === 'dusk' ? 0.92 : 1);
      var v = makeVariants(color, makeCanvas, ctxOf, tone);
      v.color = color;

      cache[scene.id] = v;
      return v;
    }

    /* 生活层 sprite：只画主角与随身陈设，透明底，按场景调色 */
    function ensureLife(scene, pose, ax, f) {
      var key = scene.id + '|' + pose + '|' + ax + '|' + f;
      if (lifeCache[key]) return lifeCache[key];
      var color = makeCanvas(LW, LH);
      var g = ctxOf(color);
      g.imageSmoothingEnabled = false;
      var P = PAL[scene.id] || PAL.office || {};
      var fy = ACTOR_FY[scene.id] != null ? ACTOR_FY[scene.id] : 26;
      var act = { pose: pose, x: ax };
      var back = LIFE_BACK[scene.id];
      if (back) back(g, P, act, ax, f);
      drawPose(g, ax, fy, P, pose, f);
      var props = LIFE_PROPS[scene.id];
      if (props) props(g, P, act, ax, f);
      var tone = scene.theme === 'light' ? 0.87 : (scene.theme === 'dusk' ? 0.92 : 1);
      var v = makeVariants(color, makeCanvas, ctxOf, tone);
      lifeCache[key] = v;
      return v;
    }

    function draw(ctx, s, box) {
      var scene = SCENE_BY_ID[s.sceneId] || SCENES[0];
      var v = ensure(scene);
      ctx.imageSmoothingEnabled = false;

      /* [原型改动] 球半径同时受高度约束：宽胶囊不会被撑出框 */
    var r = Math.min((s.lensR || LENS_R) * box.w, box.h * 0.46);
      var cx = box.x + s.lensX * box.w;
      var cy = box.y + box.h * 0.5;
      var dark = s.theme === 'dark';

      /* Z2/Z3 镜外：褪色场景 */
      ctx.drawImage(v.gray, box.x, box.y, box.w, box.h);

      /* 球外溢光 */
      var bloomR = r * 1.45;
      var bg = ctx.createRadialGradient(cx, cy, r * 0.7, cx, cy, bloomR);
      bg.addColorStop(0, dark ? 'rgba(255,232,190,0.09)' : 'rgba(255,244,222,0.05)');
      bg.addColorStop(1, 'rgba(255,240,200,0)');
      ctx.globalCompositeOperation = 'lighter';
      ctx.fillStyle = bg;
      ctx.fillRect(cx - bloomR, cy - bloomR, bloomR * 2, bloomR * 2);
      ctx.globalCompositeOperation = 'source-over';

      /* Z4 球内 */
      ctx.save();
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.clip();

      var Z = 1.22;
      ctx.drawImage(
        v.vivid, 0, 0, LW, LH,
        cx - (cx - box.x) * Z, cy - (cy - box.y) * Z, box.w * Z, box.h * Z
      );

      /* Z4-b 生活层：主角 sprite 叠在同一放大坐标系里，8fps 逐帧 */
      var act = bandAt(s.minutes == null ? 0 : s.minutes);
      if (act) {
        var mins = s.minutes == null ? 0 : s.minutes;
        var clock = s.animClock != null ? s.animClock : s.t * 90;
        var ax = Math.round(actorX(act, mins));
        var fi = Math.floor(clock * 8) % (POSE_FRAMES[act.pose] || 2);
        /* 交叉淡化只看"姿势有没有变"：换场景硬切；follow 挪一格不算切换，不淡 */
        if (lifeState.key !== scene.id) {
          lifeState.key = scene.id;
          lifeState.prev = null;
          lifeState.pose = null;
        }
        if (lifeState.pose && lifeState.pose !== act.pose) {
          lifeState.prev = { pose: lifeState.pose, ax: lifeState.ax };
          lifeState.switchClock = clock;
        } else if (lifeState.pose === act.pose) {
          /* 同姿势：跟着球挪位置，不触发淡化 */
        }
        if (!lifeState.pose) lifeState.prev = null;
        lifeState.pose = act.pose;
        lifeState.ax = ax;
        /* 暂停/定点截图时不淡化：动画时钟不前进，硬等 fade 会永远停在第 0 帧 */
        var fade = (lifeState.prev && s.playing !== false) ? (clock - lifeState.switchClock) / 0.28 : 1;
        if (fade >= 1) { fade = 1; lifeState.prev = null; }
        if (fade < 0) fade = 0;

        var lx = cx - (cx - box.x) * Z, ly = cy - (cy - box.y) * Z;
        var lw = box.w * Z, lh = box.h * Z;
        if (lifeState.prev) {
          var pv = ensureLife(scene, lifeState.prev.pose, lifeState.prev.ax, fi);
          ctx.globalAlpha = 1 - fade;
          ctx.drawImage(pv.vivid, 0, 0, LW, LH, lx, ly, lw, lh);
        }
        var lv = ensureLife(scene, act.pose, ax, fi);
        ctx.globalAlpha = fade;
        ctx.drawImage(lv.vivid, 0, 0, LW, LH, lx, ly, lw, lh);
        ctx.globalAlpha = 1;
      }

      /* Z4-c 夜间活景：月亮过中天、星子眨、显示器休眠灯、被子上的猫、零点翻页
         全部画在镜内的世界坐标系里，所以它们跟着球一起被放大平移 */
      if (scene.id === 'night') {
        drawNightLive(ctx, s, box, cx, cy, Z);
      }

      ctx.globalCompositeOperation = 'lighter';
      var gl = ctx.createRadialGradient(cx, cy - r * 0.12, 0, cx, cy, r);
      gl.addColorStop(0, dark ? 'rgba(190,200,255,0.10)' : 'rgba(255,246,220,0.05)');
      gl.addColorStop(0.55, 'rgba(255,240,200,0.03)');
      gl.addColorStop(1, 'rgba(255,240,200,0)');
      ctx.fillStyle = gl;
      ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.fill();
      ctx.globalCompositeOperation = 'source-over';

      /* 内缘变暗 */
      var vg = ctx.createRadialGradient(cx, cy, r * 0.74, cx, cy, r);
      vg.addColorStop(0, 'rgba(0,0,0,0)');
      vg.addColorStop(1, 'rgba(0,0,0,0.30)');
      ctx.fillStyle = vg;
      ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.fill();
      ctx.restore();

      /* 内缘白描边 + 左上反光 */
      ctx.strokeStyle = 'rgba(255,255,255,0.55)';
      ctx.lineWidth = Math.max(1, r * 0.020);
      ctx.beginPath(); ctx.arc(cx, cy, r - ctx.lineWidth * 0.5, 0, Math.PI * 2); ctx.stroke();
      ctx.strokeStyle = 'rgba(255,255,255,0.26)';
      ctx.lineWidth = Math.max(1.5, r * 0.055);
      ctx.beginPath(); ctx.arc(cx, cy, r * 0.92, Math.PI * 1.12, Math.PI * 1.40); ctx.stroke();

      /* Z5 色散环 */
      if (!ring || Math.abs(ring.r - r) > 0.5) ring = { r: r, data: buildRing(r, makeCanvas, ctxOf) };
      var S = ring.data.size;
      ctx.globalCompositeOperation = 'lighter';
      ctx.drawImage(ring.data.img, cx - S / 2, cy - S / 2, S, S);
      ctx.globalCompositeOperation = 'source-over';

      /* Z6 时间徽章 */
      drawBadge(ctx, s, box, cx, cy, r);
    }

    function drawNightLive(ctx, s, box, cx, cy, Z) {
      var mins = s.minutes == null ? 0 : s.minutes;
      var clock = s.animClock != null ? s.animClock : s.t * 90;
      var st = stageAt(mins);
      var p = st && st.span ? (mins - st.from) / st.span : 0;
      var lx = cx - (cx - box.x) * Z, ly = cy - (cy - box.y) * Z;
      var sc = box.w * Z / LW;

      ctx.save();
      ctx.translate(lx, ly);
      ctx.scale(sc, sc);

      /* 月亮：窗右半边往上爬（镜头夜里只罩得住床和窗的右沿，放窗左看不见） */
      var mx = 31 + 14 * p, my = 13.4 - 4.6 * Math.sin(Math.PI * p);
      var halo = ctx.createRadialGradient(mx, my, 0, mx, my, 5);
      halo.addColorStop(0, 'rgba(214,220,246,0.22)');
      halo.addColorStop(1, 'rgba(214,220,246,0)');
      ctx.fillStyle = halo;
      ctx.beginPath(); ctx.arc(mx, my, 9, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = 'rgba(232,229,208,0.92)';
      ctx.beginPath(); ctx.arc(mx, my, 1.9, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = 'rgba(206,206,196,0.55)';
      ctx.beginPath(); ctx.arc(mx - 0.6, my - 0.4, 0.7, 0, Math.PI * 2); ctx.fill();

      /* 星子：窗格里 18 颗，各自眨自己的 */
      for (var i = 0; i < 18; i++) {
        var sx = 30 + ((i * 37) % 18) + 0.5;
        var sy = 6 + ((i * 53) % 11) + 0.5;
        var tw = 0.25 + 0.6 * Math.abs(Math.sin(clock * 1.7 + i * 1.3));
        ctx.fillStyle = 'rgba(226,232,255,' + tw.toFixed(2) + ')';
        var big = (i % 5 === 0);
        ctx.fillRect(sx, sy, big ? 1.4 : 1, big ? 1.4 : 1);
      }

      /* 显示器休眠灯：睡着以后那点蓝绿一呼一吸 */
      var led = (Math.floor(clock / 1.1) % 2) === 0;
      ctx.fillStyle = led ? 'rgba(120,233,222,0.92)' : 'rgba(120,233,222,0.16)';
      ctx.fillRect(105, 14, 1, 1);
      if (led) {
        ctx.fillStyle = 'rgba(120,233,222,0.16)';
        ctx.fillRect(104, 13, 3, 3);
      }

      /* 月光斜着落在被子上：一条慢慢呼吸的亮带，空镜也不至于死 */
      var beam = 0.10 + 0.04 * Math.sin(clock * 0.6);
      var bg = ctx.createLinearGradient(52, 8, 94, 26);
      bg.addColorStop(0, 'rgba(176,196,240,0)');
      bg.addColorStop(0.45, 'rgba(176,196,240,' + beam.toFixed(3) + ')');
      bg.addColorStop(1, 'rgba(176,196,240,0)');
      ctx.fillStyle = bg;
      ctx.beginPath();
      ctx.moveTo(64, 8); ctx.lineTo(82, 8);
      ctx.lineTo(96, 26); ctx.lineTo(72, 26);
      ctx.closePath(); ctx.fill();

      /* 被子上的猫：蜷在床右头，尾巴一摆一摆，呼吸看得见 */
      var tail = Math.floor(clock * 5) % 4;
      var catY = 14 + (Math.floor(clock * 1.4) % 2);
      ctx.fillStyle = 'rgba(30,34,44,0.75)';               /* 影子，把猫压在床面上 */
      ctx.fillRect(75, catY + 4, 10, 1);
      ctx.fillStyle = 'rgba(154,160,180,1)';
      ctx.fillRect(76, catY, 8, 4);                        /* 蜷起来的身子 */
      ctx.fillRect(83, catY - 1, 3, 3);                    /* 头 */
      ctx.fillRect(83, catY - 2, 1, 1);                    /* 左耳 */
      ctx.fillRect(85, catY - 2, 1, 1);                    /* 右耳 */
      ctx.fillStyle = 'rgba(96,102,120,1)';                /* 背上的两道虎斑 */
      ctx.fillRect(77, catY, 1, 4);
      ctx.fillRect(79, catY, 1, 4);
      ctx.fillStyle = 'rgba(178,186,206,1)';               /* 胸前那撮白 */
      ctx.fillRect(80, catY + 2, 3, 2);
      ctx.fillStyle = 'rgba(226,236,255,1)';               /* 睁着的眼睛 */
      ctx.fillRect(84, catY, 1, 1);
      ctx.fillRect(85, catY, 1, 1);
      ctx.fillStyle = 'rgba(154,160,180,1)';
      ctx.fillRect(74, catY + 2 + (tail === 1 || tail === 2 ? 1 : 0), 2, 1);
      ctx.fillRect(73, catY + 1 + (tail === 2 ? 1 : 0), 1, 1);

      /* 床尾那盏地灯的余光，证明屋里有人 */
      var lamp = 0.10 + 0.05 * Math.sin(clock * 0.9);
      var lg = ctx.createRadialGradient(110, 12, 0, 110, 12, 10);
      lg.addColorStop(0, 'rgba(255,206,132,' + lamp.toFixed(3) + ')');
      lg.addColorStop(1, 'rgba(255,206,132,0)');
      ctx.fillStyle = lg;
      ctx.fillRect(98, 1, 26, 24);

      /* 睡着时头顶飘的 Zzz */
      var np = bandAt(mins);
      if (np && (np.pose === 'lieBed' || np.pose === 'lieTurn')) {
        var zf = (clock % 3.6) / 3.6;
        var za = (1 - zf) * 0.55;
        ctx.fillStyle = 'rgba(206,220,255,' + za.toFixed(2) + ')';
        var zx = 62 + zf * 5, zy = 9 - zf * 4;
        ctx.fillRect(zx, zy, 2, 1);
        ctx.fillRect(zx + 1, zy + 1, 1, 1);
        ctx.fillRect(zx, zy + 2, 2, 1);
      }

      /* 零点翻页：跨过 00:00 的那几秒，镜里轻轻亮一下 */
      var dayStart = SCHED.dayStart || 0;
      var mid = (1440 - dayStart) % 1440;
      var d = Math.abs(mins - mid); if (d > 720) d = 1440 - d;
      if (d < 5) {
        var a = (1 - d / 5) * 0.26;
        var g = ctx.createRadialGradient(LW / 2, LH / 2, 0, LW / 2, LH / 2, LW * 0.45);
        g.addColorStop(0, 'rgba(214,220,246,' + a.toFixed(3) + ')');
        g.addColorStop(1, 'rgba(214,220,246,0)');
        ctx.fillStyle = g;
        ctx.fillRect(0, 0, LW, LH);
      }
      ctx.restore();
    }

    function drawBadge(ctx, s, box, cx, cy, r) {
      var night = s.theme === 'dark';
      /* [原型改动] 以高度换算基准，宽胶囊时徽章不会撑满整条 */
      var base = Math.min(box.w, box.h * 3.4);
      var bw = base * (night ? 0.124 : 0.112);
      var bh = base * 0.036;
      var bx = cx - bw / 2;
      var by = cy + r - bh - base * 0.014;
      var rr = bh / 2;

      ctx.fillStyle = 'rgba(14,16,20,0.76)';
      ctx.beginPath();
      if (ctx.roundRect) {
        ctx.roundRect(bx, by, bw, bh, rr);
      } else {
        ctx.moveTo(bx + rr, by);
        ctx.arcTo(bx + bw, by, bx + bw, by + bh, rr);
        ctx.arcTo(bx + bw, by + bh, bx, by + bh, rr);
        ctx.arcTo(bx, by + bh, bx, by, rr);
        ctx.arcTo(bx, by, bx + bw, by, rr);
      }
      ctx.fill();

      var text = s.clockText || '07:30';
      var fs = bh * 0.68;
      ctx.fillStyle = 'rgba(255,255,255,0.95)';
      ctx.font = '600 ' + fs.toFixed(1) + 'px ui-monospace, SFMono-Regular, Menlo, monospace';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      var sp = fs * 0.10, widths = [], total = 0;
      for (var i = 0; i < text.length; i++) {
        var w = ctx.measureText(text[i]).width + sp;
        widths.push(w); total += w;
      }
      var x = bx + bw / 2 - total / 2;
      if (night) {
        var pad = fs * 0.55;
        x = bx + bw / 2 - (total + pad) / 2 + pad;
        var sxp = x - pad * 0.55, syp = by + bh / 2;
        ctx.fillStyle = 'rgba(226,232,255,0.85)';
        ctx.beginPath();
        ctx.moveTo(sxp, syp - fs * 0.34); ctx.lineTo(sxp + fs * 0.13, syp);
        ctx.lineTo(sxp, syp + fs * 0.34); ctx.lineTo(sxp - fs * 0.13, syp);
        ctx.closePath(); ctx.fill();
      }
      for (var j = 0; j < text.length; j++) {
        ctx.fillText(text[j], x + widths[j] / 2, by + bh / 2 + fs * 0.02);
        x += widths[j];
      }
    }

    return {
      draw: draw,
      invalidate: function () {
        cache = {}; ring = null; lifeCache = {};
        lifeState = { key: '', pose: '', ax: 0, prev: null, switchClock: 0 };
      },
      lensHit: function (s, box, px, py) {
        /* [原型改动] 球半径同时受高度约束：宽胶囊不会被撑出框 */
    var r = Math.min((s.lensR || LENS_R) * box.w, box.h * 0.46);
        var cx = box.x + s.lensX * box.w;
        var cy = box.y + box.h * 0.5;
        var dx = px - cx, dy = py - cy;
        return dx * dx + dy * dy <= r * r * 1.1;
      }
    };
  }

  return {
    LW: LW, LH: LH, SCENES: SCENES, LENS_R: LENS_R,
    minutesAt: minutesAt, tAt: tAt, segU: segU, update: update, initialState: initialState,
    clockText: clockText, sceneSpan: sceneSpan, createRenderer: createRenderer,
    stageAt: stageAt, stageSpan: stageSpan, lensWorldX: lensWorldX, bandAt: bandAt,
    setSchedule: setSchedule, getSchedule: getSchedule, scheduleConfig: scheduleConfig,
    DEFAULT_SCHEDULE: DEFAULT_SCHEDULE,
    actorX: actorX, POSE_FRAMES: POSE_FRAMES, version: '0.8.4'
  };
});
