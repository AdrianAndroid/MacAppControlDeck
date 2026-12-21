## MODIFIED Requirements

### Requirement: CI 发布产物的指定要求校验

CI SHALL 在上传产物或发布 GitHub Release 前，校验应用的 designated requirement 与项目固定签名要求一致。

#### Scenario: 匹配固定发布身份

- **WHEN** CI 构建了通过完整性校验的应用包
- **THEN** 仅当 designated requirement 包含固定 Bundle ID 和固定证书根指纹时才允许上传或发布
- **AND** Intel 与 Apple Silicon runner 使用同一固定签名校验

#### Scenario: 签名与固定发布身份不一致

- **WHEN** CI 构建包使用了不同的证书，或 designated requirement 缺少固定 Bundle ID
- **THEN** CI 校验失败且不上传发布产物

#### Scenario: 临时 runner 导入自签名证书

- **WHEN** CI 将证书及私钥从发布 Secret 导入临时钥匙串
- **THEN** CI 在建立仅限代码签名的信任前，核对证书指纹与项目固定指纹一致
- **AND** 如果证书不匹配或签名身份仍不可用，CI 在编译前失败
