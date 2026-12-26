# 设计：Clash 接入二维码（会话式限时分享）

## 目标与约束

- 目的单一：IP 变了能立刻扫码换一份对准新 IP 的配置。
- 服务不常驻：默认没有任何可访问入口，点一次开一条限时通道。
- 复用 App 现有网络设施，不新增监听端口、不起外部进程、不落盘。

## 架构

```
点击「生成接入二维码」
   └─ ClashShareSession.start(ttl: 600s)
        token(8 位) + expireAt + downloadCount
   └─ 请求时 ClashProfileBuilder.build(ip: LANAddress.localIPv4(), probe: ClashConfigProbe)

手机 Clash 客户端
   └─ GET http://<lan-ip>:47615/clash/s/<token>.yaml
        ├─ 无活动会话 / token 不匹配 / 已过期 → 404（不区分原因）
        └─ 命中 → 实时生成 yaml → text/yaml, Cache-Control: no-store，downloadCount += 1
   └─ 客户端用 yaml 里的 Mac-LAN(http) 指向 <lan-ip>:<mixed-port>
```

- 端口固定复用 `DeckHTTPServer`（默认 47615），由 `RemoteControlModule` 启停；本模块不持有 socket。
- 会话是**进程内状态**，不落盘；App 退出自然清零。
- 会话到期由 `Timer` 主动收敛，`authorize` 时再做一次时间校验兜底（防止休眠期间定时器不跑）。

## 关键数据

`ClashShareSession.Snapshot`
- `token: String`（8 位大小写字母数字，排除易混字符）
- `startedAt: Date`、`expireAt: Date`
- `downloadCount: Int`、`lastDownloadAt: Date?`
- 计算属性 `remaining: TimeInterval`、`isExpired`

`ClashShareHealth`
- `processRunning`：`pgrep -f verge-mihomo`
- `portListening`：`lsof -nP -iTCP:<port> -sTCP:LISTEN`
- `allowLan` / `mixedPort` / `authentication`：读 Clash Verge 运行时配置
  `~/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/clash-verge.yaml`

配置读取用逐行 key 解析（`mixed-port:`、`allow-lan:`、`authentication:` 后面的 `user:pass` 列表），不引入 YAML 依赖；读不到时兜底 `mixedPort=7897`、`allowLan=false`，并在界面标出「未检测到 Clash Verge」。

## yaml 形态

沿用 `~/bin/macmini/configs/clash-android-lan-mac.yaml` 的结构，动态字段替换：

```yaml
mixed-port: 7890        # 手机本地端口
allow-lan: false
mode: rule
proxies:
  - name: "Mac-LAN"
    type: http
    server: <请求时刻的 LAN IP>
    port: <mixed-port>
    # authentication 存在时补 username/password
proxy-groups:
  - name: PROXY
    type: select
    proxies: [Mac-LAN, DIRECT]
rules:
  - GEOIP,CN,DIRECT
  - MATCH,PROXY
```

注释头写入生成时间、Mac 地址、端口、链式代理说明与「地址变了重新扫码」。

## 界面

420×560 固定尺寸窗口，SwiftUI + `NSHostingController`，风格与设置页卡片一致：

1. 标题栏右侧状态徽章：未开启（灰）/ 剩余 mm:ss（绿，末 60 秒转橙）/ 已失效（红）。
2. 主体：200×200 二维码（CoreImage 生成，白底 6pt 圆角）；下方等宽字体 URL + 复制按钮；倒计时进度条；下载计数与最近下载时间。
3. 底部：主按钮「生成接入二维码」；进行中变为「再延 10 分钟」+「立即结束」。
4. 环境检查区：三行状态点；异常时顶部黄色提示条给修复指引（异常不阻止生成，只提示）。
5. IP 变化提示：窗口每 5 秒轮询，地址变化时重画二维码并显示「Mac 地址已变更（旧 → 新）」。
6. 到期：二维码盖半透明遮罩 + 「已失效」，按钮回到「重新生成」。

## 安全

- 无会话时路由 404，不泄露「token 错」与「未开启」的区别。
- token 每次生成都重新随机，会话结束即废弃；不做长期可用 token。
- 分享内容不含任何机场节点/订阅密钥，泄露后果 = 他人能用本机代理；因此默认关闭、限时、可一键结束。
- 复用 `HostPolicy` 白名单（只允许本机局域网 IP / localhost / .local），不额外放宽。

## 取舍

- 不做整份 yaml 的 base64 离线码：历史实测部分客户端不认，订阅 URL 才是可靠主路径。
- 不做公网隧道：需要 frp 远端改动与明文 token 暴露，收益低，留作以后独立开关。
- 不把 yaml 落盘缓存：只有实时生成才能保证 `server` 永远是当前 IP。
