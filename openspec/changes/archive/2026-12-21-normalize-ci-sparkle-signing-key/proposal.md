## Why

CI 已完成双架构打包和代码签名。生成 appcast 时，工作流把 Sparkle 已编码的私钥解码成二进制，工具要求 UTF-8 格式的 Base64 文件。

## What Changes

CI 在编译前将已有 Secret 规范化为 Sparkle 接受的文本格式，并验证它导出的公钥与版本中的公钥一致。

## Capabilities

更新 `stable-code-signing` 的 CI 签名校验。

## Impact

仅涉及 CI 的 appcast 签名准备。无用户可见入口。

## 非目标

沿用签名密钥、Sparkle 公钥、应用签名证书和现有发布标签。
