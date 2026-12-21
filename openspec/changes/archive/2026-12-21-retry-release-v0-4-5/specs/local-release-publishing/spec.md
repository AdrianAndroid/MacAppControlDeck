## ADDED Requirements

### Requirement: CI 兜底可用的构建环境

CI SHALL 在标准 macOS runner 上构建并验证 arm64 与 x86_64 双架构发布包。生成 appcast 时 SHALL 使用本次构建解析的 Sparkle 工具。

#### Scenario: CI 使用 Intel runner

- **WHEN** CI 在 macOS 26 Intel runner 上兜底发布
- **THEN** 产物仍包含 arm64 与 x86_64 两种架构，并通过固定应用签名校验
- **AND** 生成 appcast 使用 SwiftPM 架构构建目录或默认构建目录中的 Sparkle 工具
