# universal 包 lipo 合并后补回 Sparkle rpath

## Why

v0.4.3 首次发布后发现 universal 包无法启动：

```
dyld: Library not loaded: @rpath/Sparkle.framework/Versions/B/Sparkle
Referenced from: .../MacAppControlDeck.app/Contents/MacOS/MacAppControlDeck
Reason: tried: '.../Contents/MacOS/Sparkle.framework/Versions/B/Sparkle' (no such file)
```

根因：`deck_embed_sparkle` 对单架构产物用 `install_name_tool -add_rpath @executable_path/../Frameworks` 补了 rpath，之后 `package-release.sh` 用 `lipo -create` 把 arm64 / x86_64 两份「未经补 rpath 的 swift build 产物」合并覆盖，单架构阶段补的 rpath 被整体丢掉，只剩 `@loader_path`，dyld 便去 `Contents/MacOS/` 下找 Sparkle。

已核实 v0.4.2 的 universal 发布包同样缺这条 rpath（从 Release 下载解包后 `otool -l` 计数为 0），即该缺陷自 universal 打包启用以来一直存在；日常从 `build.sh` 安装不受影响，只有下载发布包的用户会启动即崩。

## What Changes

- `Build/signing.sh` 新增幂等 helper `deck_ensure_frameworks_rpath <executable>`：`otool -l` 里没有该 rpath 才 `install_name_tool -add_rpath`。
- `Build/package-release.sh` 在 lipo 合并 universal 主程序之后、以及单架构分支组装之后，各调用一次。
- v0.4.3 的 Release 与 tag 删除后按修复脚本重建重发（同一版本号、同一 appcast 口径）。

## Capabilities

`stable-code-signing`：发布包可启动性校验。

## Impact

- `Build/signing.sh`、`Build/package-release.sh`
- 发布说明 `Docs/releases/v0.4.3.md` 增加该修复条目
- 已验证：重建后 universal 主程序 `otool -l` 含 2 条 `@executable_path/../Frameworks`（两架构各一条），覆盖安装到 `/Applications` 后正常启动、`/api/time` 正常返回

## 非目标

- 不改签名身份、Bundle ID、`SUPublicEDKey` 与 appcast 口径。
- 不回溯重发 v0.4.2 及更早的历史 Release（在 v0.4.3 说明中注明受影响）。
