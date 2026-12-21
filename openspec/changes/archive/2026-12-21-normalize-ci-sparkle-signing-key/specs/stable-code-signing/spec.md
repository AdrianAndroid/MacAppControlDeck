## ADDED Requirements

### Requirement: CI 预检 Sparkle 更新密钥

CI SHALL 在编译前准备 Sparkle 接受的 Base64 文本私钥文件并验证其公钥与 `SUPublicEDKey` 一致。临时文件仅在 runner 上使用，CLI 输出不得包含私钥。

#### Scenario: 已有 Secret 编码

- **WHEN** CI 读取 Base64 种子，或读取额外封装一层 Base64 的现有 Secret
- **THEN** CI 将已有种子规范化为同一个 Sparkle 文本私钥格式，并在公钥匹配后继续构建

#### Scenario: 公钥不匹配

- **WHEN** Secret 格式错误或无法导出版本中记录的公钥
- **THEN** CI 在编译和发布前失败
