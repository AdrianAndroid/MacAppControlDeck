# remote-web-panel（delta）

## ADDED Requirements

### Requirement: 副屏主题体系

副屏页面主题 SHALL 由「手动选择 > 天气联动 > 场景与时段」三层规则解析，共 9 套主题：`morning`、`metro`、`office-am`、`office-pm`、`rain`、`snow`、`mist`、`dusk`、`dark`；旧 `light` 令牌 SHALL 保留为兜底别名。像素街景引擎的绘制色调 MUST NOT 因主题细分而改变。

#### Scenario: 场景与时段

- **WHEN** 时间胶囊处于公寓晨光 / 早高峰地铁 / 办公室 / 晚高峰地铁 / 跨夜场景
- **THEN** 页面分别使用 morning / metro / 办公室主题 / dusk / dark
- **AND** 办公室场景按 14:00 分界使用 office-am（上午）或 office-pm（午后）

#### Scenario: 天气联动

- **WHEN** 白天族主题下天气族为雨（含雷）、雪、雾（含霾）
- **THEN** 页面分别切到 rain / snow / mist 主题
- **WHEN** 处于 dusk 或 dark 场景
- **THEN** 天气不覆盖主题（夜间下雨仍保持夜晚配色）
- **AND** 天气族切换需连续两次天气渲染一致（迟滞），天气关闭回退场景主题，加载失败保持上次

#### Scenario: 手动选择

- **WHEN** 用户在 设置 → 副屏 → 外观 把「页面主题」从「跟随自动」改为任一主题
- **THEN** 副屏整页锁定为该主题，场景与天气不再改写
- **WHEN** 改回「跟随自动」
- **THEN** 恢复三层自动规则
- **AND** 设置变更经事件推送使已打开的副屏整页重载

#### Scenario: 主题令牌完整

- **WHEN** 渲染任一新主题
- **THEN** 该主题定义了全套令牌（底色、文字、叠层、卡片材质、边框、chrome）
- **AND** 浅色家族主题关闭天气图标反相（深色线稿），深色家族反相为白色
- **AND** 每套主题的文字色与背景对比度不低于 WCAG AA（4.5:1）

#### Scenario: 非胶囊布局不受影响

- **WHEN** 副屏以非胶囊模块布局渲染
- **THEN** 页面保持默认深色令牌，主题解析不生效，与升级前一致
