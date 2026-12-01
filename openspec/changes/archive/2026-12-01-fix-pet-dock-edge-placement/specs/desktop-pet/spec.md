# desktop-pet（delta）

## ADDED Requirements

### Requirement: 快捷栏屏幕边缘落点

快捷栏 SHALL 优先贴在桌宠下方；下方空间不足时翻到桌宠上方。落点 MUST 夹在桌宠所在屏幕的 `visibleFrame` 内并四边留 4pt 内缩，不得超出屏幕或贴死边缘，保证最外一格可点击。

#### Scenario: 正常贴下方

- **WHEN** 桌宠下方空间足够
- **THEN** 快捷栏底边贴桌宠底边，水平居中

#### Scenario: 底部边缘翻转

- **WHEN** 桌宠贴近屏幕底部、下方放不下快捷栏
- **THEN** 快捷栏翻到桌宠上方显示，不被裁出屏幕

#### Scenario: 左右边缘内缩

- **WHEN** 桌宠贴左/右屏幕边
- **THEN** 快捷栏水平夹在屏幕内并留 4pt，最外一格完整可见、可点击

#### Scenario: 越界兜底

- **WHEN** 桌宠窗口本身部分出屏
- **THEN** 快捷栏仍完整落在可见区内
