## ADDED Requirements

### Requirement: 按需刷新权限状态
应用 SHALL 在权限界面显示时立即刷新，并在点击系统设置入口后每两秒刷新，最多持续 30 秒。

#### Scenario: 后台运行
- **WHEN** 用户没有操作权限入口，或短时刷新已经到期
- **THEN** 应用不定时检查权限，设备列表继续独立刷新
