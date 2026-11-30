# remote-web-panel（delta）

## ADDED Requirements

### Requirement: 主天气图标随主题着色

副屏天气卡的主天气图标 SHALL 跟随副屏主题令牌着色：浅色主题下是深色线稿，黄昏与深色主题下是白色线稿。图标素材本身的写死颜色 MUST NOT 让图标在任一主题下与背景同色而不可见。

#### Scenario: 浅色主题（白天场景）

- **WHEN** 时间胶囊切到 `data-theme="light"`，页面底色为米白
- **THEN** 主天气图标呈深色线稿，与 `--ink` 同色系，清晰可见
- **AND** 不再出现白图标落在浅色背景上的不可见状态

#### Scenario: 黄昏与深色主题

- **WHEN** 主题为 `dusk` 或 `dark`
- **THEN** 主天气图标反相为白色线稿，与浅色文字同色系

#### Scenario: 默认深色与其它布局

- **WHEN** 页面没有主题属性（默认深色底）
- **THEN** 主天气图标保持白色，与升级前一致

#### Scenario: 减少动态与静态图标

- **WHEN** `prefers-reduced-motion: reduce`，加载 Meteocons 静态 SVG
- **THEN** 静态图标用 `currentColor` 跟随 `--ink`，三种主题下都可见

#### Scenario: 回归防护

- **WHEN** 构建副屏页面
- **THEN** 主图标 CSS 使用主题变量而不是写死的反相
- **AND** 浅色主题块内关闭反相，避免主题切换后再次出现不可见图标
