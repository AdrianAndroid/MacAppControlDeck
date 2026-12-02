# capture-overlay-parity（delta）

## ADDED Requirements

### Requirement: 钉图拖动与控件命中

钉图拖动 SHALL 使用屏幕绝对坐标计算位移，MUST NOT 与系统 background drag 叠加；右上角控件区 SHALL 按视图翻转方向正确排除，按钮点击不得被拖动逻辑吞掉。

#### Scenario: 拖动稳定

- **WHEN** 按住钉图移动鼠标
- **THEN** 窗口跟随鼠标平滑移动，无来回抖动

#### Scenario: 关闭按钮

- **WHEN** 悬停后点击右上角 ×
- **THEN** 钉图关闭；该区域按下不触发窗口拖动

#### Scenario: 编辑与缩放

- **WHEN** 点击右上角编辑 / 百分比复位
- **THEN** 对应动作正常触发
