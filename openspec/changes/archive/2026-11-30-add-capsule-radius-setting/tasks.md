# tasks

- [x] 1.1 `ScreenCapsuleConfig` 增加 `radius`，`normalized` 校验并回落 `pill`
- [x] 1.2 旧 JSON 缺 `radius` 时解码回落 `pill`，避免整包解析失败
- [x] 1.3 设置页「胶囊圆角」三档单选，改动立即下发
- [x] 2.1 卡片圆角抽成 `--card-radius`，卡片与胶囊 `card` 档共用
- [x] 2.2 胶囊边框与画布圆角走 `--capsule-radius`，三档由 `data-capsule-radius` 驱动
- [x] 3.1 竖屏胶囊模式改四行 grid，四块不再互相压
- [x] 3.2 竖屏天气卡压缩 + 只留三天预报 + 隐藏小时条，文字不裁
- [x] 3.3 竖屏月历单元格收紧，5 行不叠字
- [x] 4.1 单测：半径归一化 / 解码回落 / 令牌与竖屏 grid 断言
- [x] 4.2 390×844、430×932、360×780 与 1280×760 截图核对
