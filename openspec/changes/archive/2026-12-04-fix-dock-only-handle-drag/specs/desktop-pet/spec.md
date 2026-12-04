# desktop-pet（delta）

## ADDED Requirements

### Requirement: 仅栏手柄拖动跟手

仅快捷栏模式的四向手柄 SHALL 在拖动时 1:1 跟随鼠标位移，MUST NOT 因窗口移动而丢失拖动事件。手柄 SHALL 独立于快捷栏窗口存在，并在松手时持久化锚点。

#### Scenario: 按下拖动

- **WHEN** 按住手柄移动鼠标
- **THEN** 快捷栏与手柄同步位移，位移量与鼠标移动一致，中途不中断

#### Scenario: 窗口贴边

- **WHEN** 拖动到屏幕任意边缘
- **THEN** 手柄与快捷栏一起被夹在可见区内

#### Scenario: 松手

- **WHEN** 松开鼠标
- **THEN** 位置写入 `pet.dockOnly.anchor.<screenID>`，下次进入仅栏模式仍在原处
