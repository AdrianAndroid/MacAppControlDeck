import AppKit
import SwiftUI

@MainActor
final class ClashShareWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    var onClose: (() -> Void)?
    var isOpen: Bool { window?.isVisible == true }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingController(rootView: ClashShareView())
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Clash 接入"
        window.subtitle = "扫码把本机 Clash 分享给局域网设备"
        window.contentViewController = hosting
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func shutdown() {
        window?.delegate = nil
        window?.close()
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        // 关窗即作废：不留任何可继续访问的入口。
        ClashShareSession.shared.invalidate()
        window = nil
        onClose?()
    }
}

struct ClashShareView: View {
    @ObservedObject private var session = ClashShareSession.shared
    @ObservedObject private var state = DeckState.shared

    @State private var health = ClashShareHealth()
    @State private var host: String?
    @State private var changeNote: String?
    @State private var now = Date()
    @State private var copied = false
    @State private var tick = 0

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if let guidance = health.guidance {
                warningBanner(guidance)
            }

            qrArea

            if isActive, let text = subscriptionURLText {
                urlRow(text)
                countdown
                downloadRow
            }

            Spacer(minLength: 0)

            environmentSection
            actionRow
        }
        .padding(20)
        .frame(width: 420, height: 560, alignment: .topLeading)
        .onAppear {
            refreshEnvironment()
            updateHost()
        }
        .onReceive(timer) { _ in
            now = Date()
            tick += 1
            updateHost()
            if tick % 5 == 0 { refreshEnvironment() }
        }
    }

    // MARK: - 状态

    private var isActive: Bool {
        guard let snapshot = session.snapshot else { return false }
        return snapshot.expireAt > now
    }

    private var remaining: TimeInterval {
        session.remaining(at: now)
    }

    private var subscriptionURLText: String? {
        guard let host, let token = session.snapshot?.token else { return nil }
        let port = state.serverStatus.port
        guard port > 0 else { return nil }
        return "http://\(host):\(port)/clash/s/\(token).yaml"
    }

    private var badge: (text: String, color: Color) {
        if health.guidance != nil, !isActive {
            return ("● 环境异常", .orange)
        }
        guard let snapshot = session.snapshot else {
            return ("● 未开启", .secondary)
        }
        if snapshot.expireAt <= now {
            return ("● 已失效", .red)
        }
        return ("● 剩余 \(mmss(remaining))", remaining <= 60 ? .orange : .green)
    }

    // MARK: - 区块

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Clash 接入")
                .font(.headline)
            Spacer()
            Text(badge.text)
                .font(.caption.weight(.medium))
                .foregroundStyle(badge.color)
        }
    }

    private var qrArea: some View {
        VStack(spacing: 10) {
            ZStack {
                if isActive, let text = subscriptionURLText, let image = QRCodeImage.make(text) {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 200, height: 200)
                        .padding(12)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            Color.secondary.opacity(0.35),
                            style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                        )
                        .frame(width: 224, height: 224)
                        .overlay(
                            VStack(spacing: 6) {
                                Image(systemName: "qrcode")
                                    .font(.system(size: 34))
                                    .foregroundStyle(.tertiary)
                                Text(session.snapshot == nil ? "通道未开启" : "二维码已失效")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        )
                }
            }
            .frame(height: 224)

            Text(isActive ? "手机 Clash 扫码导入订阅（FlClash / ClashMetaForAndroid）"
                          : "点下面的按钮生成二维码，通道 10 分钟后自动关闭")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

            if let changeNote {
                Text(changeNote)
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func urlRow(_ url: String) -> some View {
        HStack(spacing: 8) {
            Text(url)
                .font(.system(size: 11, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            Button(copied ? "已复制" : "复制") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            }
            .controlSize(.small)
        }
    }

    private var countdown: some View {
        let total = max(session.ttl, 1)
        let value = min(1.0, max(0, remaining / total))
        return HStack(spacing: 8) {
            ProgressView(value: value)
                .tint(remaining <= 60 ? .orange : .green)
            Text("\(mmss(remaining)) / \(mmss(total))")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 108, alignment: .trailing)
        }
    }

    private var downloadRow: some View {
        Group {
            if let snapshot = session.snapshot, snapshot.downloadCount > 0 {
                Text("已被下载 \(snapshot.downloadCount) 次 · 最近 \(snapshot.lastDownloadAt.map { Self.timeFormatter.string(from: $0) } ?? "—")")
            } else {
                Text("还没有设备取到配置，手机需与 Mac 处于同一局域网")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var environmentSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("环境检查")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            healthRow(ok: health.processRunning, title: "Clash Verge 进程", detail: health.processRunning ? "运行中" : "未运行")
            healthRow(ok: health.portListening, title: "混合端口 \(health.mixedPort)", detail: health.portListening ? "监听中" : "无监听")
            healthRow(ok: health.allowLan, title: "允许局域网", detail: health.allowLan ? "已开启" : "未开启")
            healthRow(ok: host != nil, title: "本机地址", detail: host ?? "未获取到局域网 IP")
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

    private var actionRow: some View {
        HStack(spacing: 10) {
            if isActive {
                Button("再延 10 分钟") { session.extend() }
                Spacer()
                Button("立即结束") { session.invalidate() }
                    .keyboardShortcut(.escape, modifiers: [])
            } else {
                Button(session.snapshot == nil ? "生成接入二维码" : "重新生成二维码") {
                    session.start()
                    changeNote = nil
                }
                .keyboardShortcut(.defaultAction)
                Spacer()
            }
        }
    }

    private func warningBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.system(size: 11))
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }

    // MARK: - 刷新

    private func updateHost() {
        let next = LANAddress.localIPv4()
        guard next != host else { return }
        if let previous = host, let next {
            changeNote = "Mac 地址已变更（\(previous) → \(next)），二维码已更新"
        }
        host = next
    }

    private func refreshEnvironment() {
        DispatchQueue.global(qos: .utility).async {
            let health = ClashShareHealth.check()
            DispatchQueue.main.async {
                self.health = health
            }
        }
    }

    private func mmss(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded()))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
