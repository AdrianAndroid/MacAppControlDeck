# capture-overlay-parity（delta）

## ADDED Requirements

### Requirement: 钉图可拖动与重复钉图

钉剪贴板生成的钉图窗口 SHALL 支持在图片区域按住拖动（右上角编辑/关闭/缩放控件区域除外），并在连续钉图时把新窗口置于最上层。窗口 MUST 保持 nonactivating，不抢走其它应用焦点。

#### Scenario: 拖动钉图

- **WHEN** 在钉图图片区域按住并移动鼠标
- **THEN** 窗口跟随鼠标移动，松手停在当前位置
- **AND** 在右上角编辑 / 关闭 / 百分比区域按下时不拖动窗口，按钮正常响应

#### Scenario: 连续钉图

- **WHEN** 用户多次执行「钉剪贴板内容」
- **THEN** 每张都生成独立窗口，最新一张位于最上层且可见（级联偏移 26pt）
- **AND** 旧钉图仍然可拖动、可关闭

#### Scenario: 不抢焦点

- **WHEN** 钉图出现或拖动
- **THEN** 前台应用保持不变，钉图仍是 nonactivating 面板
