# app-control Specification

## Purpose
TBD - created by archiving change add-core-control-loop. Update Purpose after archive.

## Requirements

### Requirement: 按 Bundle ID 定位目标应用

系统 SHALL 以应用的 Bundle Identifier 为唯一主键定位目标应用，并在按钮配置中同时保存显示名与可执行路径作为辅助信息。

#### Scenario: Bundle ID 正常定位

- **WHEN** 收到激活请求且该 Bundle ID 对应的应用已安装
- **THEN** 系统用 `NSWorkspace` 按 Bundle ID 找到应用与路径，并继续执行启动或激活
- **AND** 找到多个同名应用时选择优先级最高的安装位置（如 `/Applications`）

#### Scenario: 应用已卸载或路径失效

- **WHEN** 按钮绑定的 Bundle ID 在本机找不到任何已安装应用
- **THEN** 不执行任何动作，向前端返回明确的"应用未找到（可能已卸载）"错误
- **AND** Mac 端 UI 中的该按钮显示"应用缺失"标记，提示用户重新绑定

### Requirement: 启动未运行的应用

系统 SHALL 在目标应用未运行时通过 `NSWorkspace.openApplication` 启动它，并以系统回调结果确认是否成功。

#### Scenario: 应用未运行

- **WHEN** 目标应用不在 `NSWorkspace.runningApplications` 列表中
- **THEN** 调用 `NSWorkspace.shared.openApplication(at:configuration:)` 启动应用
- **AND** 启动成功返回"已启动"，启动失败（如应用损坏）返回真实错误信息

#### Scenario: 应用路径存在但启动被系统拒绝

- **WHEN** 启动回调返回错误（如 Gatekeeper 阻止、应用损坏）
- **THEN** 不报告"已启动"，向前端返回包含系统错误描述的失败信息

### Requirement: 激活已运行的应用并切到前台（含跨桌面空间）

系统 SHALL 采用"等价真人点击 Dock"的激活路径，在具备辅助功能权限时优先通过 Dock 图标 AXPress 完成激活，从而复用系统调度中心的跨空间规则；成功与否以"目标应用是否成为前台应用"为唯一条件。Dock 图标匹配 MUST 跳过标题为空或归一化后为空的项。各级激活策略的等待上限 MUST 保证失败路径在 10 秒内收敛。

#### Scenario: Dock 中存在多个空标题项

- **WHEN** 辅助功能遍历 Dock 子项时遇到标题为空或归一化后为空的项（如分隔符、空格图标）
- **THEN** 系统跳过该项，不把它当作目标应用的图标按下
- **AND** 只有标题与目标应用名匹配的非空 Dock 项才会执行 AXPress

#### Scenario: 已运行未隐藏的应用（辅助功能已授权）

- **WHEN** 目标应用正在运行、未被隐藏，且本程序已获得辅助功能权限
- **THEN** 在 Dock 中定位该应用的图标项并执行 `AXPress`，由 Dock 进程完成激活
- **AND** 若系统开关「切换到某个应用程序时，会切换到包含该应用程序的打开窗口的空间」开启，系统自行切到窗口所在空间
- **AND** 目标应用成为前台后返回"已切换到前台"

#### Scenario: 已运行但窗口在其他桌面空间（含 JetBrains 类应用的卡死态）

- **WHEN** 目标应用被系统标记为前台但窗口位于其他桌面空间，常规激活 API 已失效
- **THEN** Dock 图标 AXPress 仍 SHALL 生效并完成空间切换（实测可恢复）
- **AND** 不因"进程内窗口可见性为 0"而判定失败或提示重启应用

#### Scenario: 目标应用不在 Dock 中

- **WHEN** Dock 中不存在该应用的图标项
- **THEN** 依次尝试 AXRaise 目标窗口（取消最小化后 `kAXRaiseAction`）、`activate(from:)`、LSOpen
- **AND** 全部未达成前台时，如实返回失败原因与当前前台应用

#### Scenario: 已被隐藏的应用

- **WHEN** 目标应用处于隐藏（hidden）状态
- **THEN** 激活后由系统取消隐藏并切到前台，返回结果中说明"已取消隐藏"

#### Scenario: 成功判定不依赖窗口列表

- **WHEN** 判定激活是否成功
- **THEN** 仅以 `NSWorkspace.frontmostApplication` 是否为目标应用作为成功条件
- **AND** `CGWindowListCopyWindowInfo` 的可见性结果只写入诊断日志，不作为成功或失败依据
- **AND** 应用已成为前台但可见窗口数为 0 时判定成功并立即返回，不继续尝试后续兜底策略，不返回"未能切前台，当前前台=目标应用"这类自相矛盾结果

#### Scenario: 激活失败快速收敛

- **WHEN** 各级激活策略均未让目标应用成为前台
- **THEN** 每条策略的等待上限不超过 2 秒（Dock 点击 2 秒、AXRaise 1.5 秒、上下文激活与 LSOpen 各 1.5 秒）
- **AND** 全部策略在 10 秒内收敛并返回真实失败原因
- **AND** 成功路径的响应时间不受失败等待上限影响

#### Scenario: 已运行但无可见窗口

- **WHEN** 目标应用正在运行但没有任何可见窗口（如菜单栏应用）
- **THEN** 激活照常执行，并按 `activationPolicy` 如实反馈"无可见窗口"
- **AND** 系统不模拟键盘快捷键或菜单命令去强制新建窗口

### Requirement: 最小化窗口的恢复与如实反馈

系统 SHALL 在目标应用窗口最小化时执行常规激活，并且只在系统行为可确认时报告窗口恢复成功。

#### Scenario: 窗口最小化的应用被激活

- **WHEN** 目标应用的所有窗口都被最小化，用户请求激活
- **THEN** 执行 `activate`，由系统恢复最小化窗口（多数应用下有效）
- **AND** 若激活回调后无法确认窗口已重新可见，反馈"已激活，但未能确认最小化窗口已恢复"，不谎报成功

### Requirement: 多窗口应用的行为边界

系统 SHALL 对同一应用多窗口的情形采用系统默认选择（激活的前台窗口），并在文档中说明该限制。

#### Scenario: 同一应用多个窗口

- **WHEN** 目标应用打开了多个窗口
- **THEN** 激活应用由系统选择其当前主窗口（通常为最近使用的窗口）
- **AND** 第一版不提供按具体窗口选择的能力

### Requirement: 不干扰其他应用

系统 SHALL 只对请求的目标应用执行启动与激活，绝不关闭、移动、修改其他应用或系统状态。

#### Scenario: 只影响目标应用

- **WHEN** 执行任意一次启动或激活
- **THEN** 其他运行中的应用不被退出、隐藏、移动窗口或修改
- **AND** 不执行任何 shell 命令、不做系统配置变更

### Requirement: 空间切换的系统能力与前置设置

系统 SHALL 把跨桌面空间的切换交给 macOS 官方行为完成，并在 UI 与文档中显式告知关键系统开关，不承诺无条件切换。

#### Scenario: 用户打开设置说明

- **WHEN** 用户查看 Mac 端说明或使用文档
- **THEN** 能看到开关键名、完整路径（桌面与程序坞 → 调度中心 →「切换到某个应用程序时，会切换到包含该应用程序的打开窗口的空间」）以及"未开启时表现为只切菜单栏、不跳桌面"的说明
- **AND** 文档给出判断方法：手动点 Dock 图标也不跳桌面即为此开关问题

#### Scenario: 空间切换未达到预期时不伪造成功

- **WHEN** 激活动作已成功但用户仍停留在原空间（窗口在其他空间的切换由系统决定）
- **THEN** 界面反馈为"已激活"，并附带"若未切换空间，请检查上述系统设置"的指引
- **AND** 不出现"已切换空间"这类未经确认的措辞

### Requirement: 连续激活最新优先

激活流水线 SHALL 只保留最新一次请求：新请求开始时，仍在执行中的旧请求 MUST 在下一个检查点停止后续策略并返回 `superseded`，不得把前台从新请求已切到的应用抢回去。

#### Scenario: 连点两个不同按钮

- **WHEN** 用户在 1 秒内先后点击 A、B 两个应用
- **THEN** A 的流水线在下一个检查点退出，B 完成激活并保持前台
- **AND** 页面/菜单不弹「A 未完成」之类的失败提示

#### Scenario: 慢应用兜底

- **WHEN** 先点的应用在 Dock 点击后 2 秒内没有成为前台，用户已点另一个应用
- **THEN** 旧请求不再继续 AXRaise / LSOpen 兜底

#### Scenario: 单次点击不受影响

- **WHEN** 只点击一次
- **THEN** 行为与升级前一致，结果状态照常返回

### Requirement: 同 bundleID 多实例与无窗口应用的激活

当同一 `bundleID` 存在多个进程（例如 Chrome 的旧实例与 helper 进程）时，激活流水线 SHALL 选择「真正在用的实例」：前台实例优先，其次选择拥有 AX 窗口的实例，再次选择 `regular` 策略实例，最后才取第一个。激活成功判定 SHALL 在已授权辅助功能时额外要求 `regular` 应用至少存在一个未最小化的 AX 窗口；不满足时 MUST 继续执行后续策略，而不是直接报成功。`regular` 应用一个窗口都没有时，流水线 SHALL 发送一次 LSOpen（等价 `open -a`）以触发 `applicationShouldHandleReopen` 让应用重开窗口。

#### Scenario: 多个实例只有一个有窗口

- **WHEN** 同 bundleID 下有 0 窗口与有窗口两类实例，用户点击应用按钮
- **THEN** 激活与 AXRaise 落在有窗口的实例上，窗口来到前台
- **AND** 诊断日志的窗口数统计该 bundleID 全部实例

#### Scenario: 窗口被最小化

- **WHEN** 目标应用已在前台但窗口被最小化
- **THEN** 不直接判定成功，继续执行 AXRaise 取消最小化并置于前台

#### Scenario: 一个窗口都没有

- **WHEN** 目标 regular 应用在跑但没有任何窗口
- **THEN** 流水线发送 LSOpen reopen，让应用自己新建窗口
- **AND** 若仍然没有窗口，反馈「已切到前台，但这个应用当前没有任何窗口」，不谎报成功

#### Scenario: 未授权辅助功能

- **WHEN** 未授权辅助功能
- **THEN** 成功判定退回「目标成为前台」的旧行为，不因读不到 AX 窗口误报失败
