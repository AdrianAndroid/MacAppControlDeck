## Why

准备发布包含手机面板运行应用、K380 功能键和应用激活修复的 v0.4.4。本机缺少正式发行身份及 Sparkle 发版凭据，需要使用现有 CI 兜底。

## What Changes

- 更新版本至 0.4.4、构建号至 10，补充发布说明。
- 在 CI 上传或发布前校验构建产物的 Bundle ID、designated requirement 和固定证书。

## Capabilities

- 更新 `stable-code-signing` 的 CI 发布校验要求。

## Impact

影响 GitHub Release 的产物校验、版本号和文档。无用户可见入口。

## 非目标

签名证书、Sparkle 公钥、更新源与本机安装路径沿用既有配置。
