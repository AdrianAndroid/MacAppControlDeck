# clash-share Specification

## Purpose
把本机 Clash 以订阅二维码按需、限时分享给局域网设备：默认没有入口，点一次开 10 分钟通道，关窗/到期/退出即作废。

## Requirements

### Requirement: 按需限时的 Clash 接入分享

系统 SHALL 提供「Clash 接入」模块，把本机 Clash 以订阅链接分享给局域网设备；分享能力默认不存在，只有用户主动点击后才开启一条限时通道。

通道有效期默认 10 分钟，可在会话内续期；关闭窗口、到期或退出应用任一条件成立即立即失效。

系统 SHALL 复用已有局域网 HTTP 服务的端口，不新增监听端口、不启动外部进程、不写入静态配置文件。

#### Scenario: 默认不可访问

- **WHEN** 用户未点击「生成接入二维码」（从未开启或已结束会话）
- **THEN** `GET /clash/s/<token>.yaml` 一律返回 404，且不区分「未开启」与「token 错误」

#### Scenario: 点击后限时可用

- **WHEN** 用户点击「生成接入二维码」
- **THEN** 生成一次性随机 token 与 10 分钟有效期，窗口显示 `http://<当前局域网 IP>:<端口>/clash/s/<token>.yaml` 的二维码
- **AND** 会话内重复请求同一路径可再次获取配置（客户端自动刷新订阅不会失败）
- **AND** 每次成功下载都累加计数并在窗口显示下载次数与最近下载时间

#### Scenario: 关闭或到期立即作废

- **WHEN** 用户关闭分享窗口、点击「立即结束」，或有效期到达
- **THEN** 该 token 立即失效，同一路径回到 404

### Requirement: 配置按请求实时生成

返回的 yaml SHALL 在请求时生成：代理 `server` 使用请求时刻本机首选局域网 IPv4，端口取自 Clash Verge 运行时配置 `mixed-port`（读取失败兜底 7897），并在 Clash Verge 配置了 `authentication` 时补上 `username`/`password`。

yaml SHALL 指向本机混合端口做链式转发，不包含任何机场节点或订阅密钥；客户端本地 `mixed-port` 保持 7890、`allow-lan: false`，代理组为 `PROXY(select)=[Mac-LAN, DIRECT]`，规则为 `GEOIP,CN,DIRECT` + `MATCH,PROXY`。

#### Scenario: 换网络后配置跟着变

- **WHEN** Mac 的局域网 IP 因 DHCP 变化后用户重新生成
- **THEN** 新 yaml 的 `server` 等于新的当前 IP，二维码也指向新 IP 的订阅地址

#### Scenario: 分享窗口打开期间地址变化

- **WHEN** 分享窗口已打开且检测到局域网 IP 或端口变化
- **THEN** 窗口自动重画二维码并在界面提示「Mac 地址已变更」

### Requirement: 环境自检与故障提示

系统 SHALL 在分享窗口与设置页展示三项检查结果：`verge-mihomo` 进程是否运行、混合端口是否在监听、Clash Verge 是否开启 `allow-lan`。

任一检查失败时 SHALL 给出可执行的修复指引（打开 Clash Verge → 设置 → 打开局域网连接），并且不阻止用户生成二维码。

#### Scenario: Clash 未运行

- **WHEN** `verge-mihomo` 未运行或混合端口无监听
- **THEN** 环境检查显示异常状态并给出修复指引，用户仍可选择继续生成

### Requirement: 内置快捷入口

系统 SHALL 在 `BuiltinActions` 中注册 `clashShare.open`（名称「打开 Clash 接入」），使其可在「设置 → 按钮 → 添加内置操作」中添加，并随菜单栏「快捷操作」与手机面板「快捷操作」出现。

#### Scenario: 从内置操作打开

- **WHEN** 用户添加 `clashShare.open` 并触发
- **THEN** 打开 Clash 接入分享窗口
