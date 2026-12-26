import XCTest
@testable import MacAppControlDeck

final class ClashProfileBuilderTests: XCTestCase {
    private func config(port: Int = 7897, allowLan: Bool = true, auth: [String] = [], found: Bool = true) -> ClashRuntimeConfig {
        ClashRuntimeConfig(mixedPort: port, allowLan: allowLan, authentication: auth, configPath: "/tmp/x", found: found)
    }

    func testUsesPassedHostAndPort() {
        let yaml = ClashProfileBuilder.build(host: "192.168.18.180", config: config())
        XCTAssertTrue(yaml.contains("server: 192.168.18.180"))
        XCTAssertTrue(yaml.contains("port: 7897"))
        XCTAssertTrue(yaml.contains("name: \"Mac-LAN\""))
        XCTAssertTrue(yaml.contains("GEOIP,CN,DIRECT"))
        XCTAssertTrue(yaml.contains("MATCH,PROXY"))
        XCTAssertFalse(yaml.contains("username:"), "无认证时不应写入账号密码")
    }

    func testClientSideStaysLocal() {
        let yaml = ClashProfileBuilder.build(host: "10.0.0.2", config: config())
        XCTAssertTrue(yaml.contains("mixed-port: 7890"))
        XCTAssertTrue(yaml.contains("allow-lan: false"))
    }

    func testFallsBackToDefaultPort() {
        let yaml = ClashProfileBuilder.build(host: "10.0.0.2", config: config(port: 0))
        XCTAssertTrue(yaml.contains("port: 7897"))
    }

    func testAddsAuthenticationWhenConfigured() {
        let yaml = ClashProfileBuilder.build(host: "10.0.0.2", config: config(auth: ["deckuser:deckpass"]))
        XCTAssertTrue(yaml.contains("username: \"deckuser\""))
        XCTAssertTrue(yaml.contains("password: \"deckpass\""))
    }

    func testProbeParsesRuntimeConfigFile() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("clash-verge-\(UUID().uuidString).yaml")
        try """
        mixed-port: 7899
        allow-lan: true
        authentication:
          - "u:p"
        proxies: []
        """.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }

        let parsed = ClashConfigProbe.load(path: url.path)
        XCTAssertTrue(parsed.found)
        XCTAssertEqual(parsed.mixedPort, 7899)
        XCTAssertTrue(parsed.allowLan)
        XCTAssertEqual(parsed.authenticationPair?.user, "u")
        XCTAssertEqual(parsed.authenticationPair?.password, "p")
    }

    func testProbeMissingFileKeepsDefaults() {
        let parsed = ClashConfigProbe.load(path: "/tmp/definitely-not-here-\(UUID().uuidString).yaml")
        XCTAssertFalse(parsed.found)
        XCTAssertEqual(parsed.mixedPort, 7897)
        XCTAssertFalse(parsed.allowLan)
        XCTAssertNil(parsed.authenticationPair)
    }
}

@MainActor
final class ClashShareSessionTests: XCTestCase {
    override func tearDown() async throws {
        ClashShareSession.shared.invalidate()
    }

    func testDefaultTTLIsTenMinutes() {
        XCTAssertEqual(ClashShareSession.defaultTTL, 600, accuracy: 0.001)
    }

    func testStartIssuesTokenAndAuthorizes() {
        let session = ClashShareSession.shared
        let snapshot = session.start()
        XCTAssertEqual(snapshot.token.count, 8)
        XCTAssertTrue(session.isActive)
        XCTAssertTrue(session.authorize(token: snapshot.token))
        XCTAssertFalse(session.authorize(token: "wrong000"))
    }

    func testInvalidateClosesImmediately() {
        let session = ClashShareSession.shared
        let snapshot = session.start()
        session.invalidate()
        XCTAssertFalse(session.isActive)
        XCTAssertFalse(session.authorize(token: snapshot.token))
    }

    func testExpiredSessionRejectsToken() {
        let session = ClashShareSession.shared
        let snapshot = session.start(ttl: 0.05)
        let expectation = expectation(description: "expired")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { expectation.fulfill() }
        wait(for: [expectation], timeout: 1)
        XCTAssertFalse(session.authorize(token: snapshot.token))
    }

    func testExtendKeepsTokenAndPushesExpiry() {
        let session = ClashShareSession.shared
        let snapshot = session.start(ttl: 1)
        session.extend(by: 600)
        XCTAssertEqual(session.snapshot?.token, snapshot.token)
        XCTAssertGreaterThan(session.remaining(), 500)
    }

    func testDownloadCounterAccumulates() {
        let session = ClashShareSession.shared
        session.start()
        session.registerDownload()
        session.registerDownload()
        XCTAssertEqual(session.snapshot?.downloadCount, 2)
        XCTAssertNotNil(session.snapshot?.lastDownloadAt)
    }

    func testTokensAreNotShared() {
        let first = ClashShareSession.makeToken()
        let second = ClashShareSession.makeToken()
        XCTAssertNotEqual(first, second)
    }
}

final class ClashShareRouterTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("deck-clash-share-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
        Task { @MainActor in ClashShareSession.shared.invalidate() }
    }

    private func makeRouter() -> APIRouter {
        APIRouter(store: ConfigStore(directory: directory),
                  pairing: PairingManager(),
                  activator: FakeAppControl())
    }

    private func request(_ path: String) -> HTTPRequest {
        HTTPRequest(method: "GET", path: path, headers: ["Host": "127.0.0.1"], body: Data())
    }

    func testReturns404WithoutSession() async {
        let router = makeRouter()
        let response = await router.handle(request("/clash/s/deadbeef.yaml"))
        XCTAssertEqual(response.status, 404)
    }

    func testReturnsYamlForActiveSession() async {
        let router = makeRouter()
        let token = await MainActor.run { ClashShareSession.shared.start().token }
        let response = await router.handle(request("/clash/s/\(token).yaml"))
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(response.contentType, "text/yaml; charset=utf-8")
        let yaml = String(data: response.body, encoding: .utf8) ?? ""
        XCTAssertTrue(yaml.contains("name: \"Mac-LAN\""))
        XCTAssertTrue(yaml.contains("MATCH,PROXY"))
        let count = await MainActor.run { ClashShareSession.shared.snapshot?.downloadCount }
        XCTAssertEqual(count, 1)
    }

    func testWrongTokenStays404() async {
        let router = makeRouter()
        _ = await MainActor.run { ClashShareSession.shared.start().token }
        let response = await router.handle(request("/clash/s/not-the-token.yaml"))
        XCTAssertEqual(response.status, 404)
    }

    func testInvalidatedSessionReturns404() async {
        let router = makeRouter()
        let token = await MainActor.run { ClashShareSession.shared.start().token }
        await MainActor.run { ClashShareSession.shared.invalidate() }
        let response = await router.handle(request("/clash/s/\(token).yaml"))
        XCTAssertEqual(response.status, 404)
    }
}

/// 真起一个 HTTP 监听，用 URLSession 走真实网络验证「未开启 404 / 会话内 200」。
final class ClashShareServerE2ETests: XCTestCase {
    func testRealServerGate() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("deck-clash-e2e-\(UUID().uuidString)")
        let router = APIRouter(store: ConfigStore(directory: directory),
                               pairing: PairingManager(),
                               activator: FakeAppControl())
        let server = DeckHTTPServer(router: router)
        let status = server.start(preferredPort: 47980)
        XCTAssertTrue(status.running, status.errorText ?? "")
        defer { server.stop() }
        let base = "http://127.0.0.1:\(status.port)"

        var (_, idle) = try await URLSession.shared.data(from: URL(string: base + "/clash/s/abcdefgh.yaml")!)
        var code = (idle as? HTTPURLResponse)?.statusCode
        XCTAssertEqual(code, 404)

        let token = await MainActor.run { ClashShareSession.shared.start().token }
        let (data, active) = try await URLSession.shared.data(from: URL(string: base + "/clash/s/\(token).yaml")!)
        code = (active as? HTTPURLResponse)?.statusCode
        XCTAssertEqual(code, 200)
        let yaml = String(data: data, encoding: .utf8) ?? ""
        XCTAssertTrue(yaml.contains("name: \"Mac-LAN\""))
        XCTAssertTrue(yaml.contains("server: "))

        await MainActor.run { ClashShareSession.shared.invalidate() }
        (_, idle) = try await URLSession.shared.data(from: URL(string: base + "/clash/s/\(token).yaml")!)
        code = (idle as? HTTPURLResponse)?.statusCode
        XCTAssertEqual(code, 404)
        try? FileManager.default.removeItem(at: directory)
    }
}

final class ClashShareHealthTests: XCTestCase {
    func testHealthyHasNoGuidance() {
        var health = ClashShareHealth()
        health.processRunning = true
        health.portListening = true
        health.allowLan = true
        health.vergeConfigFound = true
        XCTAssertTrue(health.isHealthy)
        XCTAssertNil(health.guidance)
    }

    func testAllowLanOffGivesGuidance() {
        var health = ClashShareHealth()
        health.processRunning = true
        health.portListening = true
        health.vergeConfigFound = true
        XCTAssertFalse(health.isHealthy)
        XCTAssertEqual(health.guidance?.contains("局域网连接"), true)
    }

    func testPortCheckSeesOwnListener() throws {
        // 起一个本地监听，确认 connect 探测能识别「在听」。
        let listener = try SocketListener(port: 0)
        defer { listener.close() }
        XCTAssertNotNil(listener.port)
        let health = ClashShareHealth.check(config: ClashRuntimeConfig(mixedPort: Int(listener.port ?? 0),
                                                                      allowLan: true,
                                                                      authentication: [],
                                                                      configPath: "",
                                                                      found: true))
        XCTAssertTrue(health.portListening)
    }
}

/// 用 BSD socket 起一个最小监听，仅供端口探测断言使用。
final class SocketListener {
    private let fd: Int32
    let port: UInt16?

    init(port: UInt16) throws {
        let socketFD = socket(AF_INET, SOCK_STREAM, 0)
        guard socketFD >= 0 else { throw NSError(domain: "socket", code: 1) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(port.bigEndian)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, listen(socketFD, 4) == 0 else {
            Darwin.close(socketFD)
            throw NSError(domain: "socket", code: 2)
        }
        self.fd = socketFD
        var actual = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &actual) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(socketFD, $0, &length)
            }
        }
        self.port = UInt16(bigEndian: actual.sin_port)
    }

    func close() { Darwin.close(fd) }
}
