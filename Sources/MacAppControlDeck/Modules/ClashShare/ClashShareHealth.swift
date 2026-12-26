import Foundation

/// 分享前的一次环境自检：Clash 在跑、端口在听、局域网允许接入，三者缺一手机就连不通。
struct ClashShareHealth: Equatable {
    var processRunning = false
    var portListening = false
    var allowLan = false
    var mixedPort = 7897
    var authenticationRequired = false
    var vergeConfigFound = false
    var checkedAt = Date()

    var isHealthy: Bool { processRunning && portListening && allowLan }

    var guidance: String? {
        if !vergeConfigFound {
            return "未找到 Clash Verge 配置，确认已安装并至少启动过一次。"
        }
        if !processRunning {
            return "Clash Verge 未运行：打开 Clash Verge 并选好节点，否则手机连上来没有出口。"
        }
        if !portListening {
            return "混合端口 \(mixedPort) 没有监听：在 Clash Verge 里确认端口未被改掉或占用。"
        }
        if !allowLan {
            return "未开启局域网连接：Clash Verge → 设置 → 打开「局域网连接」。"
        }
        return nil
    }

    static func check(config: ClashRuntimeConfig = ClashConfigProbe.load()) -> ClashShareHealth {
        var health = ClashShareHealth()
        health.mixedPort = config.mixedPort > 0 ? config.mixedPort : 7897
        health.allowLan = config.allowLan
        health.authenticationRequired = !config.authentication.isEmpty
        health.vergeConfigFound = config.found
        health.processRunning = isProcessRunning(matching: "verge-mihomo")
        health.portListening = isPortListening(port: health.mixedPort)
        health.checkedAt = Date()
        return health
    }

    // MARK: - 进程与端口探测

    private static func isProcessRunning(matching pattern: String) -> Bool {
        let result = run("/usr/bin/pgrep", ["-f", pattern])
        if result.status == 127 { return false }
        return result.status == 0
    }

    /// 直接对 127.0.0.1 做一次 TCP 连接：macOS 上 lsof 查别的进程 socket
    /// 常因权限拿不到结果，而 connect 失败即"没人听"、成功即"在听"，最可靠。
    private static func isPortListening(port: Int) -> Bool {
        guard port > 0, port < 65536 else { return false }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(UInt16(port).bigEndian)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")

        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }

    private static func run(_ path: String, _ arguments: [String]) -> (status: Int32, output: String) {
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return (127, "")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return (126, "")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
