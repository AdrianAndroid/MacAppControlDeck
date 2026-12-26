import AppKit
import Foundation

struct HTTPResponse {
    var status: Int
    var contentType: String
    var body: Data
    var headers: [String: String] = [:]
    var rawHeaders: [String: String] = [:]

    static func json<T: Encodable>(_ value: T, status: Int = 200) -> HTTPResponse {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(value)) ?? Data("{}".utf8)
        return HTTPResponse(status: status, contentType: "application/json; charset=utf-8", body: data)
    }

    static func text(_ string: String, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status, contentType: "text/plain; charset=utf-8", body: Data(string.utf8))
    }

    static func html(_ string: String, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status, contentType: "text/html; charset=utf-8", body: Data(string.utf8))
    }

    static func error(_ code: String, message: String, status: Int) -> HTTPResponse {
        struct E: Encodable { let error: String; let message: String }
        return json(E(error: code, message: message), status: status)
    }

    static func statusText(_ status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 403: return "Forbidden"
        case 302: return "Found"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 413: return "Payload Too Large"
        case 415: return "Unsupported Media Type"
        case 500: return "Internal Server Error"
        default: return "Status"
        }
    }
}

struct HTTPRequest {
    var method: String
    var path: String
    var headers: [String: String]
    var body: Data

    func header(_ name: String) -> String? {
        if let value = headers[name] { return value }
        return headers.first { $0.key.lowercased() == name.lowercased() }?.value
    }
}

final class APIRouter {
    let store: ConfigStore
    let pairing: PairingManager
    let activator: AppControlling
    let injector: ShortcutInjecting
    private let iconDirectory: URL
    private let ordering: AppDockOrdering
    private let defaults: UserDefaults
    private let runningSnapshot: @MainActor () -> [PetDockRunningApp]
    private let maxBodySize = 4096
    private let quickActionQueue = DispatchQueue(label: "deck.quick-actions", qos: .userInitiated)
    private let logger = RequestLogger.shared

    init(store: ConfigStore,
         pairing: PairingManager,
         activator: AppControlling,
         injector: ShortcutInjecting = KeyInjector(),
         iconDirectory: URL? = nil,
         ordering: AppDockOrdering? = nil,
         defaults: UserDefaults = .standard,
         runningSnapshot: @escaping @MainActor () -> [PetDockRunningApp] = { PetDockFeed.snapshot() }) {
        self.store = store
        self.pairing = pairing
        self.activator = activator
        self.injector = injector
        self.ordering = ordering ?? .shared
        self.defaults = defaults
        self.runningSnapshot = runningSnapshot
        self.iconDirectory = iconDirectory ?? ConfigStore.defaultDirectory().appendingPathComponent("icons")
        try? FileManager.default.createDirectory(at: self.iconDirectory, withIntermediateDirectories: true)
    }

    func handle(_ request: HTTPRequest) async -> HTTPResponse {
        let path = normalizedPath(request.path)

        guard request.method == "GET" || request.method == "POST" else {
            return .error("method-not-allowed", message: "仅支持 GET/POST", status: 405)
        }
        guard request.body.count <= maxBodySize else {
            return .error("payload-too-large", message: "请求体过大", status: 413)
        }

        // 面板入口强制带版本参数，避免 Web App / Safari 使用旧缓存页面
        if request.method == "GET",
           request.path == "/panel" || request.path == "/panel/" || request.path == "/panel/index.html" {
            var resp = HTTPResponse(status: 302, contentType: "text/plain; charset=utf-8", body: Data())
            resp.headers["Location"] = "/panel/?v=\(PanelHTML.version)"
            resp.headers["Cache-Control"] = "no-store, must-revalidate"
            return resp
        }

        // 副屏入口同样带版本参数；页面只读、免配对，缓存必须立即失效。
        // 已经带正确版本时不再跳转，保留调用方附加的查询参数（如 QA 用的 petState）。
        if request.method == "GET",
           (request.path == "/screen" || request.path == "/screen/" || request.path == "/screen/index.html"),
           Self.queryValue(request.path, "v") != ScreenHTML.version {
            var resp = HTTPResponse(status: 302, contentType: "text/plain; charset=utf-8", body: Data())
            resp.headers["Location"] = "/screen/?v=\(ScreenHTML.version)"
            resp.headers["Cache-Control"] = "no-store, must-revalidate"
            return resp
        }

        if let host = request.header("Host"), !HostPolicy.isAllowed(host) {
            return .error("bad-host", message: "拒绝的请求来源", status: 403)
        }

        // Clash 接入：会话式限时分享，未开启会话时一律 404。
        if request.method == "GET", path.hasPrefix("/clash/s/") {
            return await handleClashSubscription(path: path)
        }

        switch (request.method, path) {
        case ("GET", "/api/panel-version"):
            struct PanelVersion: Codable { let version: String }
            return .json(PanelVersion(version: PanelHTML.version))
        case ("GET", "/api/health"):
            struct Health: Codable { let ok: Bool; let app: String; let version: String }
            return .json(Health(ok: true, app: "MacAppControlDeck", version: "0.1.0"))
        case ("GET", "/api/screen/events"):
            let since = Int(Self.queryValue(request.path, "since") ?? "") ?? 0
            let revision = await ScreenEventHub.shared.wait(for: since, timeout: 15)
            struct ScreenEvent: Codable { let revision: Int }
            var response = HTTPResponse.json(ScreenEvent(revision: revision))
            response.headers["Cache-Control"] = "no-store, must-revalidate"
            return response
        case ("GET", "/api/time"):
            // 副屏时钟与月历以 Mac 时间为准，避免手机日期/时区不一致。
            let now = Date()
            let calendar = Calendar.current
            let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
            let zone = TimeZone.current
            struct Clock: Codable {
                let epoch: Double
                let offsetMinutes: Int
                let year: Int
                let month: Int
                let day: Int
                let hour: Int
                let minute: Int
                let second: Int
                let timeZone: String
                let iso: String
                let screenVersion: String
            }
            var response = HTTPResponse.json(Clock(epoch: now.timeIntervalSince1970,
                                                   offsetMinutes: zone.secondsFromGMT(for: now) / 60,
                                                   year: comps.year ?? 0,
                                                   month: comps.month ?? 0,
                                                   day: comps.day ?? 0,
                                                   hour: comps.hour ?? 0,
                                                   minute: comps.minute ?? 0,
                                                   second: comps.second ?? 0,
                                                   timeZone: zone.identifier,
                                                   iso: Self.clockFormatter.string(from: now),
                                                   screenVersion: ScreenHTML.version))
            response.headers["Cache-Control"] = "no-store, must-revalidate"
            return response
        case ("GET", "/api/screen/frame"):
            // 副屏外观：横屏模块边框开关与强度。
            let frame = await MainActor.run { ScreenAppearanceSettings.shared.config }
            var appearance = HTTPResponse.json(frame)
            appearance.headers["Cache-Control"] = "no-store, must-revalidate"
            return appearance
        case ("GET", "/api/screen/display"):
            // 副屏显示：尺寸 / 桌宠 / 常亮，统一由 Mac 端下发。
            let display = await MainActor.run { ScreenDisplaySettings.shared.config }
            var config = HTTPResponse.json(display)
            config.headers["Cache-Control"] = "no-store, must-revalidate"
            return config
        case ("GET", "/api/screen/capsule"):
            // 副屏第二套模块：时间胶囊的模块开关 / 高度档位 / 七段作息。
            let capsule = await MainActor.run { ScreenCapsuleSettings.shared.config }
            var capsuleResponse = HTTPResponse.json(capsule)
            capsuleResponse.headers["Cache-Control"] = "no-store, must-revalidate"
            return capsuleResponse
        case ("GET", "/api/screen/countdown"):
            // 副屏下班倒计时：阶段与目标时间由 Swift 算，页面只做倒数。
            let offWork = await MainActor.run { OffWorkSettings.shared.config }
            var countdown = HTTPResponse.json(OffWorkCountdown.snapshot(now: Date(), config: offWork))
            countdown.headers["Cache-Control"] = "no-store, must-revalidate"
            return countdown
        case ("GET", "/api/weather"):
            // 只读天气：不返回坐标、API Host、凭据或 JWT。
            let config = await MainActor.run { WeatherSettings.shared.config }
            var response = HTTPResponse.json(await WeatherService.shared.snapshot(for: config))
            response.headers["Cache-Control"] = "no-store, must-revalidate"
            return response
        case ("POST", "/api/screen/presence"):
            return handleScreenPresence(request)
        case ("POST", "/api/pair"):
            return await handlePair(request)
        case ("GET", "/api/buttons"):
            return await withAuth(request) { _ in await self.handleButtons() }
        case ("GET", "/api/running-app-icon"):
            return await withAuth(request) { _ in await self.handleRunningAppIcon(request.path) }
        case ("POST", "/api/activate"):
            return await withAuth(request) { _ in await handleActivate(request) }
        default:
            return handleStatic(path: path)
        }
    }

    /// Clash 接入：只有存在活动分享会话且 token 一致时才返回配置。
    /// 未开启、已结束、token 不匹配都返回同一个 404，不向外区分原因。
    private func handleClashSubscription(path: String) async -> HTTPResponse {
        var token = String(path.dropFirst("/clash/s/".count))
        if token.hasSuffix(".yaml") { token.removeLast(".yaml".count) }
        let authorized = await MainActor.run { ClashShareSession.shared.authorize(token: token) }
        guard authorized else {
            return .error("not-found", message: "未找到该资源", status: 404)
        }
        // 每次请求实时生成：server 永远取这一刻的局域网 IP，端口取 Clash Verge 运行时配置。
        let config = ClashConfigProbe.load()
        let host = LANAddress.localIPv4() ?? "127.0.0.1"
        let yaml = ClashProfileBuilder.build(host: host, config: config)
        await MainActor.run { ClashShareSession.shared.registerDownload() }
        var response = HTTPResponse(status: 200,
                                    contentType: "text/yaml; charset=utf-8",
                                    body: Data(yaml.utf8))
        response.headers["Cache-Control"] = "no-store, must-revalidate"
        return response
    }

    private func normalizedPath(_ rawPath: String) -> String {
        if let index = rawPath.range(of: "?") {
            return String(rawPath[..<(index.lowerBound)])
        }
        return rawPath
    }

    private func withAuth(_ request: HTTPRequest,
                          _ handler: (DeviceRecord) async -> HTTPResponse) async -> HTTPResponse {
        var token: String?
        if let auth = request.header("Authorization"), auth.hasPrefix("Bearer ") {
            token = String(auth.dropFirst("Bearer ".count))
        } else if let headerToken = request.header("X-Device-Token") {
            token = headerToken
        }
        guard let token, !token.isEmpty, let device = store.device(token: token) else {
            return .error("unauthorized", message: "凭证无效或未配对", status: 401)
        }
        store.touchDevice(token: token)
        return await handler(device)
    }

    private func handleScreenPresence(_ request: HTTPRequest) -> HTTPResponse {
        struct Payload: Codable { var id: String }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: request.body),
              payload.id.range(of: "^[A-Za-z0-9_-]{8,64}$", options: .regularExpression) != nil else {
            return .error("bad-request", message: "登记信息无效", status: 400)
        }
        let userAgent = request.header("User-Agent") ?? ""
        let name = ScreenClientRecord.displayName(userAgent: userAgent)
        store.touchScreenClient(id: payload.id, name: name)
        return HTTPResponse(status: 204, contentType: "text/plain; charset=utf-8", body: Data())
    }

    private func handlePair(_ request: HTTPRequest) async -> HTTPResponse {
        struct Payload: Codable { var code: String; var deviceName: String }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: request.body) else {
            return .error("bad-request", message: "请求格式错误", status: 400)
        }
        switch pairing.redeem(payload.code) {
        case .ok:
            let token = PairingManager.generateToken()
            let name = payload.deviceName.isEmpty ? "未命名设备" : payload.deviceName
            store.addDevice(token: token, name: name)
            logger.log(endpoint: "/api/pair", result: "paired-\(name)", token: nil, code: nil)
            struct Resp: Codable { var token: String; var deviceName: String }
            return .json(Resp(token: token, deviceName: name))
        case .wrongCode:
            logger.log(endpoint: "/api/pair", result: "wrong-code", token: nil, code: nil)
            return .error("wrong-code", message: "配对码错误", status: 403)
        case .expired:
            return .error("expired", message: "配对码已过期，请在 Mac 端重新生成", status: 403)
        case .locked:
            return .error("locked", message: "错误次数过多，配对码已作废，请在 Mac 端重新生成", status: 403)
        case .noActiveCode:
            return .error("no-active-code", message: "请先在 Mac 端生成配对码", status: 403)
        }
    }

    private var appSource: PanelAppSource {
        PanelAppSource(rawValue: defaults.string(forKey: PanelAppSource.preferenceKey) ?? "") ?? .configured
    }

    @MainActor
    private func orderedPanelApps(from configured: [ButtonConfig], source: PanelAppSource) -> [ButtonConfig] {
        let apps = source == .running
            ? PetDockFeed.assemble(running: runningSnapshot(), configured: configured)
            : configured
        return ordering.orderedApps(from: apps)
    }

    @MainActor
    private func runningSelection(id: String) -> (button: ButtonConfig, order: [ButtonConfig])? {
        guard appSource == .running else { return nil }
        let configured = store.sortedButtons().filter { $0.kind == .app }
        let order = orderedPanelApps(from: configured, source: .running)
        guard let button = order.first(where: { $0.id == id }) else { return nil }
        return (button, order)
    }

    @MainActor
    private func runningButton(id: String) -> ButtonConfig? {
        guard appSource == .running, id.hasPrefix("running.") else { return nil }
        return PetDockFeed.assemble(running: runningSnapshot(), configured: []).first { $0.id == id }
    }

    @MainActor
    private func handleRunningAppIcon(_ path: String) -> HTTPResponse {
        guard let id = Self.queryValue(path, "id"),
              let app = runningButton(id: id),
              !app.appPath.isEmpty,
              let png = IconCache.pngData(appPath: app.appPath) else {
            return .error("not-found", message: "图标不存在", status: 404)
        }
        return HTTPResponse(status: 200, contentType: "image/png", body: png,
                            headers: ["Cache-Control": "private, no-store"])
    }

    @MainActor
    private func handleButtons() -> HTTPResponse {
        struct ButtonDTO: Codable {
            var id: String
            var kind: String
            var name: String
            var bundleID: String
            var installed: Bool
            var iconUrl: String?
            var symbol: String?
        }
        struct Resp: Codable {
            var buttons: [ButtonDTO]
            var appSource: String
        }

        let source = appSource
        let all = store.sortedButtons()
        let configuredApps = all.filter { $0.kind == .app }
        let apps = orderedPanelApps(from: configuredApps, source: source)
        let buttons = apps + all.filter { $0.kind != .app }
        let dtos = buttons.map { button -> ButtonDTO in
            guard button.kind == .app else {
                return ButtonDTO(id: button.id,
                                 kind: button.kind.rawValue,
                                 name: button.name,
                                 bundleID: "",
                                 installed: true,
                                 iconUrl: nil,
                                 symbol: button.kind == .command
                                     ? "▶"
                                     : (button.kind == .builtin
                                        ? BuiltinActions.symbol(for: button.builtinAction)
                                        : button.displaySymbol))
            }
            if source == .running {
                var icon = URLComponents()
                icon.path = "/api/running-app-icon"
                icon.queryItems = [URLQueryItem(name: "id", value: button.id)]
                return ButtonDTO(id: button.id,
                                 kind: ButtonKind.app.rawValue,
                                 name: button.name,
                                 bundleID: button.bundleID,
                                 installed: true,
                                 iconUrl: button.appPath.isEmpty ? nil : icon.string,
                                 symbol: nil)
            }
            var url: String?
            let hasIcon = IconCache.cachedIconURL(appPath: button.appPath,
                                                  cacheURL: iconDirectory.appendingPathComponent("\(button.id).png")) != nil
            if hasIcon {
                url = "/icons/\(button.id).png"
            }
            let installed = FileManager.default.fileExists(atPath: button.appPath)
                || !NSWorkspaceLike.bundleURLs(for: button.bundleID).isEmpty
            return ButtonDTO(id: button.id,
                             kind: ButtonKind.app.rawValue,
                             name: button.name,
                             bundleID: button.bundleID,
                             installed: installed,
                             iconUrl: url,
                             symbol: nil)
        }
        var response = HTTPResponse.json(Resp(buttons: dtos, appSource: source.rawValue))
        response.headers["Cache-Control"] = "private, no-store"
        return response
    }

    private func handleActivate(_ request: HTTPRequest) async -> HTTPResponse {
        struct Payload: Codable { var buttonId: String }
        guard request.header("Content-Type")?.lowercased().contains("application/json") != false else {
            return .error("unsupported-media-type", message: "Content-Type 须为 application/json", status: 415)
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: request.body),
              !payload.buttonId.isEmpty else {
            return .error("bad-request", message: "请求格式错误，需要 buttonId", status: 400)
        }
        let configuredButton = store.button(id: payload.buttonId)
        let selection = configuredButton == nil && payload.buttonId.hasPrefix("running.")
            ? await runningSelection(id: payload.buttonId)
            : nil
        guard let button = configuredButton ?? selection?.button else {
            return .error("button-not-found", message: "按钮不存在", status: 404)
        }
        switch button.kind {
        case .app:
            await MainActor.run {
                ordering.recordClick(bundleID: button.bundleID, currentOrder: selection?.order)
            }
            let outcome = await activator.activate(bundleID: button.bundleID)
            struct Resp: Codable { var status: ActivateStatus; var message: String }
            return .json(Resp(status: outcome.status, message: outcome.message))
        case .shortcut:
            guard let combo = button.shortcut else {
                return .error("bad-button-config", message: "快捷操作配置不完整，请在 Mac 端重新编辑", status: 409)
            }
            // 串行执行：连续点击（如连续切换桌面）时保证按键顺序
            let result: ShortcutInjectionResult = quickActionQueue.sync {
                injector.inject(combo)
            }
            guard result.sent else {
                return .error(result.errorCode ?? "injection-failed",
                              message: result.message,
                              status: 403)
            }
            struct Resp: Codable { var status: ActivateStatus; var message: String }
            return .json(Resp(status: .sent, message: result.message))
        case .builtin:
            guard let action = button.builtinAction else {
                return .error("bad-button-config", message: "内置操作配置不完整", status: 409)
            }
            let result: (ok: Bool, message: String) = quickActionQueue.sync {
                BuiltinActions.run(action)
            }
            guard result.ok else {
                return .error("builtin-failed", message: result.message, status: 403)
            }
            struct Resp: Codable { var status: ActivateStatus; var message: String }
            return .json(Resp(status: .sent, message: result.message))
        case .command:
            guard !button.appPath.isEmpty else {
                return .error("bad-button-config", message: "命令按钮配置不完整", status: 409)
            }
            let result: CommandRunResult = quickActionQueue.sync {
                CommandRunner.run(appPath: button.appPath,
                                  arguments: button.commandArguments ?? [])
            }
            guard result.ok else {
                return .error("command-failed", message: result.message, status: 403)
            }
            struct Resp: Codable { var status: ActivateStatus; var message: String }
            return .json(Resp(status: .sent, message: result.message))
        }
    }

    private static func queryValue(_ path: String, _ name: String) -> String? {
        guard let components = URLComponents(string: "http://localhost" + path) else { return nil }
        return components.queryItems?.first(where: { $0.name == name })?.value
    }

    private static let clockFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = .current
        return formatter
    }()

    private func handleStatic(path: String) -> HTTPResponse {
        let route = path == "/" ? "/panel/" : path

        if route == "/panel" || route == "/panel/" {
            var response = HTTPResponse.html(PanelHTML.content)
            // 面板改版后 Safari 必须立即拿到新版本（避免旧缓存导致布局问题复现）
            response.headers["Cache-Control"] = "no-store, must-revalidate"
            response.rawHeaders["Cache-Control"] = "no-store, must-revalidate"
            return response
        }
        if route == "/screen" || route == "/screen/" {
            var response = HTTPResponse.html(ScreenHTML.content)
            response.headers["Cache-Control"] = "no-store, must-revalidate"
            response.rawHeaders["Cache-Control"] = "no-store, must-revalidate"
            return response
        }
        if route.hasPrefix("/screen/icons/") {
            let name = String(route.dropFirst("/screen/icons/".count))
            guard name.hasSuffix(".svg") else {
                return .error("not-found", message: "图标不存在", status: 404)
            }
            let base = String(name.dropLast(4))
            guard let data = ScreenHTML.iconData(named: base) else {
                return .error("not-found", message: "图标不存在", status: 404)
            }
            return HTTPResponse(status: 200, contentType: "image/svg+xml", body: data,
                                headers: ["Cache-Control": "public, max-age=86400"])
        }
        if route.hasPrefix("/icons/") {
            let name = String(route.dropFirst("/icons/".count))
            let fileURL = iconDirectory.appendingPathComponent(name)
            guard name == (name as NSString).lastPathComponent,
                  let data = try? Data(contentsOf: fileURL) else {
                return .error("not-found", message: "图标不存在", status: 404)
            }
            return HTTPResponse(status: 200, contentType: "image/png", body: data,
                                headers: ["Cache-Control": "max-age=3600"])
        }
        if route == "/apple-touch-icon.png" {
            if let data = GeneratedIcon.appleTouchIconPNG() {
                return HTTPResponse(status: 200, contentType: "image/png", body: data,
                                    headers: ["Cache-Control": "max-age=86400"])
            }
            return .error("not-found", message: "未找到", status: 404)
        }
        return .error("not-found", message: "路径不存在", status: 404)
    }
}

enum HostPolicy {
    /// 防 DNS rebinding：只接受"指向本机"的 Host——
    /// 本机各局域网 IPv4、回环、私有/链路本地 IP 字面量、localhost 与 .local 名称。
    /// 不再固定比较单一 en0 地址，避免 Wi-Fi(en1) 或手输正确 IP 被误拒。
    static func isAllowed(_ rawHost: String) -> Bool {
        let host = stripPort(rawHost).lowercased()
        guard !host.isEmpty else { return false }
        if host == "localhost" { return true }
        if host.hasSuffix(".local") { return true }
        if LANAddress.localIPv4s().contains(host) { return true }
        if isLoopbackOrLocalIPv4(host) { return true }
        if isLocalIPv6(host) { return true }
        return false
    }

    private static func stripPort(_ raw: String) -> String {
        if raw.hasPrefix("[") {                       // [IPv6]:port
            guard let end = raw.firstIndex(of: "]") else { return raw }
            return String(raw[raw.index(after: raw.startIndex)..<end])
        }
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2, parts[1].allSatisfy({ $0.isNumber }) {
            return String(parts[0])                   // IPv4:port
        }
        return raw
    }

    private static func isLoopbackOrLocalIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".").compactMap { UInt8($0) }
        guard parts.count == 4, host.split(separator: ".").count == 4 else { return false }
        switch (parts[0], parts[1]) {
        case (127, _), (10, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        default: return false
        }
    }

    private static func isLocalIPv6(_ host: String) -> Bool {
        guard host.contains(":") else { return false }
        if host == "::1" { return true }
        if host.hasPrefix("fe80:") || host.hasPrefix("fe80::") { return true }
        if host.hasPrefix("fc") || host.hasPrefix("fd") { return true }   // ULA fc00::/7
        return false
    }
}

enum NSWorkspaceLike {
    static func bundleURLs(for bundleID: String) -> [URL] {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)
    }
}

final class RequestLogger {
    static let shared = RequestLogger()
    private let queue = DispatchQueue(label: "deck.logger", qos: .utility)
    private var entries: [String] = []

    func log(endpoint: String, result: String, token: String?, code: String?) {
        queue.sync {
            let line = "[\(Date())] \(endpoint) -> \(result)"
            entries.append(line)
            print(line)
        }
    }
}

enum GeneratedIcon {
    static func appleTouchIconPNG(size: CGFloat = 180) -> Data? {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        NSColor(calibratedRed: 0.16, green: 0.32, blue: 0.75, alpha: 1).setFill()
        let rect = NSRect(origin: .zero, size: NSSize(width: size, height: size)).insetBy(dx: 8, dy: 8)
        NSBezierPath(roundedRect: rect, xRadius: size * 0.2, yRadius: size * 0.2).fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * 0.44, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let string = NSAttributedString(string: "D", attributes: attributes)
        let textSize = string.size()
        string.draw(at: NSPoint(x: (size - textSize.width) / 2, y: (size - textSize.height) / 2))
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        return png
    }
}
