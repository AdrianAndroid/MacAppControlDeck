## ADDED Requirements

### Requirement: 默认只运行受影响的测试

开发任务 SHALL 仅运行覆盖本次改动及直接受影响功能的最小测试集。只有用户明确要求全量测试时，才 SHALL 运行全量 `swift test`。

#### Scenario: 任务未要求全量测试

- **WHEN** 用户没有明确要求全量测试
- **THEN** 开发者按受影响的功能使用 `swift test --filter` 选择用例
- **AND** 跨模块、依赖、构建脚本和发版准备仍按受影响范围选取用例

#### Scenario: 用户明确要求全量测试

- **WHEN** 用户明确要求全量测试
- **THEN** 开发者运行全量 `swift test`，并记录结果
