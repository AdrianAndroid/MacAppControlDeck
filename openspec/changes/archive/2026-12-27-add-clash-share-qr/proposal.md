# Clash 接入二维码（按需限时分享）

## Why

手机等外部设备要借用 Mac mini 上的 Clash Verge 出口，之前靠手工维护一份写死 IP 的 yaml，再用 `python3 -m http.server 18080` 临时托管，扫码导入。三个老问题：

1. Mac 的 DHCP 地址会漂（历史出现过 192.168.18.151 / .159 / .180），yaml 里的 `server` 一过期整份配置就不可用。
2. 那个 python 托管进程非常驻，重启或进程退出后订阅地址直接 404，而且是个游离在 App 之外的后台脏活。
3. 手工改 IP、重传文件、重出二维码，每次换网络都要折腾一遍。

目标是：点一次就能生成一个对准**当前 IP** 的二维码，扫完即用，默认不对外开任何东西。

## What Changes

- 新增模块 `clashShare`（用户可见名「Clash 接入」），自带一个按需开启的分享窗口：点「生成接入二维码」才开一条 10 分钟有效的一次性通道。
- 分享链接由 App 已有 HTTP 服务（47615）托管新路由 `GET /clash/s/<token>.yaml`，返回**按请求实时生成**的 yaml；`server` 取请求时刻的本机局域网 IP，`port` 取 Clash Verge 运行时配置的 `mixed-port`。
- 通道默认不存在：无会话时该路由一律 404；关窗、到期（10 分钟）、退出 App 立即作废；窗口内可「再延 10 分钟」。
- 窗口内提供环境三检（`verge-mihomo` 进程 / mixed-port 监听 / `allow-lan` 开启），异常时给一句修复指引；显示下载计数，验证手机是否真的取到了配置。
- 窗口打开期间每 5 秒比对当前 IP 与端口，变了自动重画二维码并在界面提示地址变更。
- 注册内置操作 `clashShare.open`，满足 R0：菜单栏「快捷操作」与手机面板均可一键打开；设置页新增「Clash 接入」一栏。
- 不新增监听端口、不常驻后台进程、不引入第三方依赖，只做局域网可达（公网分享不在本次范围）。

## Capabilities

`clash-share`（新增）：按需限时的 Clash 接入分享能力。

## Impact

- 新增 `Sources/MacAppControlDeck/Modules/ClashShare/`：`ClashShareSession.swift`、`ClashProfileBuilder.swift`、`ClashShareHealth.swift`、`ClashShareWindowController.swift`、`ClashShareModule.swift`、`ClashShareSettingsView.swift`
- `Server/APIRouter.swift`：新增 `GET /clash/s/<token>.yaml`（会话闸门 + 动态 yaml + 下载计数）
- `Control/BuiltinActions.swift`：注册 `clashShare.open`
- `UI/SettingsView.swift`：新增 `SettingsTab.clashShare` 与侧栏入口
- `App/DeckApp.swift`：注册 `ClashShareModule`
- 测试：`ClashProfileBuilderTests`（动态字段 / auth 补齐 / 兜底端口）、`ClashShareSessionTests`（开启 / 到期 / 手动结束 / token 校验）、`APIRouterTests` 增加会话闸门用例

## 非目标

- 不做公网（frp / OpenResty）分享，不做订阅地址常驻托管。
- 不写入任何文件到磁盘，不生成静态 yaml 产物。
- 不改 Clash Verge 配置、不代管其生命周期。
- 不改现有面板/副屏路由与鉴权。
