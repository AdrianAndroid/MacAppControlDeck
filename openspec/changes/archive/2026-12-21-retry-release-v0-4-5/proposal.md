## Why

v0.4.4 的 GitHub Actions 多次未能取得 Apple Silicon 托管 runner，因而没有生成发布资产。使用标准 Intel runner 重试同一套 universal 打包流程，并合入手机运行应用排序修复。

## What Changes

- 将 GitHub Actions 兜底作业切换到标准 macOS 26 Intel runner。
- 允许 appcast 生成脚本使用 universal 构建已解析的 Sparkle 工具。
- 更新版本至 0.4.5、构建号至 11。

## Capabilities

更新 `local-release-publishing` 对 CI 兜底发版的要求。

## Impact

影响 CI 打包环境、appcast 工具发现及正式版本编号。无新增用户可见入口。

## 非目标

沿用正式签名证书、Sparkle 更新密钥、现有 v0.4.4 标签和本机发布主路径。
