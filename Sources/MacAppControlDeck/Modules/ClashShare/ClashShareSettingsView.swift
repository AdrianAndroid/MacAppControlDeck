import SwiftUI

/// 设置页「Clash 接入」一栏：说明用途、显示当前会话状态与环境检查，提供生成入口。
struct ClashShareSettingsView: View {
    @ObservedObject private var session = ClashShareSession.shared
    @ObservedObject private var state = DeckState.shared

    @State private var health = ClashShareHealth()
    @State private var host: String?
    @State private var now = Date()

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("把本机 Clash 以订阅链接分享给手机等设备。默认不开启，只在点「生成」后临时开 10 分钟，关窗或到期立即失效；不新增端口、不常驻后台。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                GroupBox("通道状态") {
                    VStack(alignment: .leading, spacing: 8) {
                        infoRow("当前状态", statusText, color: statusColor)
                        infoRow("订阅地址", activeURL ?? "未开启")
                        infoRow("已下载", downloadText)
                        infoRow("有效期", "10 分钟（可续期）")
                        HStack {
                            Button(session.isActive ? "打开二维码窗口" : "立即生成二维码") {
                                ClashShareModule.shared.openShareWindow()
                            }
                            if session.isActive {
                                Button("结束分享") { session.invalidate() }
                            }
                        }
                        .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }

                GroupBox("环境检查") {
                    VStack(alignment: .leading, spacing: 6) {
                        healthRow(ok: health.processRunning, title: "Clash Verge 进程", detail: health.processRunning ? "运行中" : "未运行")
                        healthRow(ok: health.portListening, title: "混合端口 \(health.mixedPort)", detail: health.portListening ? "监听中" : "无监听")
                        healthRow(ok: health.allowLan, title: "允许局域网", detail: health.allowLan ? "已开启" : "未开启")
                        healthRow(ok: host != nil, title: "本机地址", detail: host ?? "未获取到局域网 IP")
                        if let guidance = health.guidance {
                            Text(guidance)
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }

                GroupBox("说明") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("· 配置按请求实时生成：server 永远是当前局域网 IP，换网络后重新扫码即可。")
                        Text("· 手机与 Mac 必须在同一局域网，走移动数据不可达。")
                        Text("· 这是链式代理：出口节点由 Mac 上 Clash 当前选中的节点决定，配置里不含任何机场节点。")
                        Text("· 导入姿势：FlClash / ClashMetaForAndroid 扫码导入订阅；桌面 Clash Verge 走「新建 → 从本地文件导入」。")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            host = LANAddress.localIPv4()
            refreshHealth()
        }
        .onReceive(timer) { _ in
            now = Date()
            host = LANAddress.localIPv4()
        }
    }

    // MARK: - 派生文案

    private var activeURL: String? {
        guard session.isActive, let host, let token = session.snapshot?.token else { return nil }
        let port = state.serverStatus.port
        guard port > 0 else { return nil }
        return "http://\(host):\(port)/clash/s/\(token).yaml"
    }

    private var statusText: String {
        guard let snapshot = session.snapshot else { return "未开启" }
        guard snapshot.expireAt > now else { return "已失效" }
        let remaining = max(0, Int(snapshot.expireAt.timeIntervalSince(now).rounded()))
        return "进行中 · 剩余 \(String(format: "%02d:%02d", remaining / 60, remaining % 60))"
    }

    private var statusColor: Color {
        guard let snapshot = session.snapshot else { return .secondary }
        return snapshot.expireAt > now ? .green : .red
    }

    private var downloadText: String {
        guard let snapshot = session.snapshot, snapshot.downloadCount > 0 else { return "0 次" }
        return "\(snapshot.downloadCount) 次"
    }

    private func infoRow(_ title: String, _ value: String, color: Color = .primary) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    private func healthRow(ok: Bool, title: String, detail: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "circle.fill" : "circle")
                .font(.system(size: 7))
                .foregroundStyle(ok ? Color.green : Color.secondary)
            Text(title)
                .font(.caption)
            Spacer()
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func refreshHealth() {
        DispatchQueue.global(qos: .utility).async {
            let health = ClashShareHealth.check()
            DispatchQueue.main.async { self.health = health }
        }
    }
}
