import Foundation
import Combine

/// 「Clash 接入」的分享会话：默认不存在，点一次开一条限时通道。
/// 只在内存里活着——关窗 / 到期 / 退出 App 立即作废，不落盘、不留常驻入口。
@MainActor
final class ClashShareSession: ObservableObject {
    static let shared = ClashShareSession()

    struct Snapshot: Equatable {
        var token: String
        var startedAt: Date
        var expireAt: Date
        var downloadCount: Int = 0
        var lastDownloadAt: Date?
    }

    static let defaultTTL: TimeInterval = 600

    @Published private(set) var snapshot: Snapshot?
    /// 会话时长（秒）。默认 10 分钟，抽成属性方便测试压缩时长。
    var ttl: TimeInterval = ClashShareSession.defaultTTL

    private var expiryTimer: Timer?

    var isActive: Bool {
        guard let snapshot else { return false }
        return snapshot.expireAt > Date()
    }

    func remaining(at now: Date = Date()) -> TimeInterval {
        guard let snapshot else { return 0 }
        return max(0, snapshot.expireAt.timeIntervalSince(now))
    }

    @discardableResult
    func start(ttl: TimeInterval? = nil) -> Snapshot {
        let duration = max(0.01, ttl ?? self.ttl)
        let now = Date()
        let next = Snapshot(token: Self.makeToken(),
                            startedAt: now,
                            expireAt: now.addingTimeInterval(duration))
        snapshot = next
        scheduleExpiry()
        return next
    }

    /// 续期：进行中就从现在重算一段完整时长，没有会话时等于新开一条。
    func extend(by extra: TimeInterval? = nil) {
        guard var current = snapshot else {
            start(ttl: extra)
            return
        }
        current.expireAt = Date().addingTimeInterval(max(0.01, extra ?? ttl))
        snapshot = current
        scheduleExpiry()
    }

    func invalidate() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        snapshot = nil
    }

    /// 路由侧的唯一闸门：有活动会话、未过期、token 完全一致才放行。
    func authorize(token: String) -> Bool {
        guard let snapshot, !token.isEmpty else { return false }
        guard snapshot.expireAt > Date() else {
            invalidate()
            return false
        }
        return snapshot.token == token
    }

    func registerDownload() {
        guard var current = snapshot else { return }
        current.downloadCount += 1
        current.lastDownloadAt = Date()
        snapshot = current
    }

    private func scheduleExpiry() {
        expiryTimer?.invalidate()
        guard let snapshot else { return }
        let interval = max(1, snapshot.expireAt.timeIntervalSinceNow)
        expiryTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.invalidate() }
        }
    }

    /// 8 位小写字母数字，去掉易混的 0/1/l/o，手输也不容易错。
    static func makeToken(length: Int = 8) -> String {
        let alphabet = Array("abcdefghijkmnpqrstuvwxyz23456789")
        return String((0..<length).compactMap { _ in alphabet.randomElement() })
    }
}
