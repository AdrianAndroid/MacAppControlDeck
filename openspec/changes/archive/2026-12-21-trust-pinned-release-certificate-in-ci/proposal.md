## Why

Intel runner 已编译并合并双架构产物，但 GitHub Actions 导入自签名证书后仍显示零个有效签名身份。临时 runner 需要对正式证书建立代码签名信任。

## What Changes

CI 导入后先比对证书指纹，仅对匹配的证书在临时 runner 设置代码签名信任，并在编译前验证身份可用。

## Capabilities

更新 `stable-code-signing` 的 CI 发布校验。

## Impact

只影响 GitHub Actions 的临时 runner。无用户可见入口。

## 非目标

正式签名证书、Sparkle 密钥、已有发布标签和用户本机钥匙串沿用现有配置。
