## ADDED Requirements

### Requirement: 发布包可启动性

发布包 SHALL 在签名前断言主程序包含 `@executable_path/../Frameworks` 这条 rpath，确保内嵌的 `Sparkle.framework` 能被 dyld 解析。

`lipo -create` 合并多架构后 SHALL 重新补一次该 rpath，不得依赖单架构阶段加过的 load command。

打包脚本 SHALL 在发布前实际启动一次产物（或等价的 `otool -l` 断言）作为放行条件。

#### Scenario: universal 构建

- **WHEN** `package-release.sh universal` 完成 lipo 合并
- **THEN** 主程序 `otool -l` 中存在 `@executable_path/../Frameworks`，覆盖安装后可正常启动

#### Scenario: 单架构构建

- **WHEN** 只构建 arm64 或 x86_64
- **THEN** 同样具备该 rpath，行为与 universal 一致
