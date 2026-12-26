# 任务

- [x] 建 OpenSpec 变更（proposal / design / specs delta）
- [x] `ClashShareSession.swift`：会话状态机（start / extend / invalidate / authorize / registerDownload）
- [x] `ClashProfileBuilder.swift`：Clash Verge 运行时配置探测 + yaml 生成（动态 IP / 端口 / auth 补齐 / 兜底 7897）
- [x] `ClashShareHealth.swift`：进程、端口监听、allow-lan 三检
- [x] `ClashShareWindowController.swift` + `ClashShareView`：二维码、URL、倒计时、下载计数、环境检查、IP 变化重画、到期遮罩
- [x] `ClashShareModule.swift`：FeatureModule、菜单项、`openShareWindow()`
- [x] `ClashShareSettingsView.swift`：设置页一栏（状态 / 端口 / allow-lan / 有效期说明 / 立即生成）
- [x] `APIRouter`：`GET /clash/s/<token>.yaml` 会话闸门 + 动态 yaml + 计数
- [x] `BuiltinActions`：注册 `clashShare.open`
- [x] `SettingsView`：新增 `SettingsTab.clashShare` 与侧栏项
- [x] `DeckApp`：注册模块
- [x] 测试：`ClashProfileBuilderTests`、`ClashShareSessionTests`、`APIRouterTests` 闸门用例
- [x] `swift build` + `swift test --filter`（APIRouterTests / ClashShare…）
- [x] `./Build/build.sh` + `./Build/verify-signing.sh` + 覆盖安装 + 留运行窗口
- [x] 实测：未开启 404、开启后 200 且 server=当前 IP、关窗后 404
- [x] 归档 openspec 变更并同步 `openspec/specs/clash-share/spec.md`
- [x] git commit + push
