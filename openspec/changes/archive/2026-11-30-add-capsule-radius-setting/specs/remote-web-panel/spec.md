# remote-web-panel（delta）

## ADDED Requirements

### Requirement: 胶囊圆角档位

胶囊圆角 SHALL 由 `screen.capsule.radius` 三档决定：`pill`（全圆，默认）、`card`（与时钟 / 月历 / 天气三张卡一致）、`soft`（小圆角）。

`card` 档 SHALL 复用卡片的圆角令牌，不得另抄一个近似值。

切换 SHALL 立即生效，不需要点「应用」。

#### Scenario: 与卡片一致

- **WHEN** 用户把胶囊圆角设为「与卡片一致」
- **THEN** 胶囊圆角等于卡片圆角，整块屏幕只剩一种圆角语言

#### Scenario: 未知取值

- **WHEN** 配置里 `radius` 是未知值，或来自不含该字段的旧响应
- **THEN** 按 `pill` 渲染，配置不被改写

### Requirement: 副屏竖屏排版（胶囊模式）

竖屏胶囊模式 SHALL 用四行网格依次排布时钟 / 天气 / 月历 / 胶囊，各占各自高度，不得出现胶囊压住月历、月历格互相叠字的情况。

竖屏 SHALL 隐藏天气小时条，预报只保留三天，天气卡字号与行距收紧但不得裁字。

#### Scenario: 手机竖屏比例

- **WHEN** 副屏在 390×844 一类竖屏比例下打开胶囊模式
- **THEN** 时钟表盘可读、天气五天不与月历抢高度、月历 5 行完整不叠字、胶囊单独占底部一行
