import Foundation

/// Clash Verge（verge-mihomo）运行时配置里与本模块相关的字段。
/// 只做逐行解析，不引入 YAML 依赖；读不到文件时返回默认值并标记 `found = false`。
struct ClashRuntimeConfig: Equatable {
    var mixedPort: Int = 7897
    var allowLan: Bool = false
    /// "user:pass" 形式；Clash Verge 未配置局域网认证时为空。
    var authentication: [String] = []
    var configPath: String = ""
    var found: Bool = false

    var authenticationPair: (user: String, password: String)? {
        guard let first = authentication.first else { return nil }
        guard let index = first.firstIndex(of: ":") else { return (first, "") }
        let user = String(first[..<index])
        let password = String(first[first.index(after: index)...])
        guard !user.isEmpty else { return nil }
        return (user, password)
    }
}

enum ClashConfigProbe {
    /// Clash Verge 的运行时合并配置：端口、allow-lan、authentication 都落在这里。
    static var defaultConfigPath: String {
        NSHomeDirectory()
            + "/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/clash-verge.yaml"
    }

    static func load(path: String = defaultConfigPath) -> ClashRuntimeConfig {
        var config = ClashRuntimeConfig()
        config.configPath = path
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            return config
        }
        config.found = true
        var inAuthBlock = false

        for rawLine in text.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let isIndented = rawLine.hasPrefix(" ") || rawLine.hasPrefix("\t")

            if !isIndented {
                inAuthBlock = false
                if let value = value(after: "mixed-port:", in: trimmed) {
                    if let port = Int(value) { config.mixedPort = port }
                    continue
                }
                if let value = value(after: "allow-lan:", in: trimmed) {
                    config.allowLan = value.lowercased() == "true"
                    continue
                }
                if trimmed.hasPrefix("authentication:") {
                    let rest = trimmed.dropFirst("authentication:".count)
                        .trimmingCharacters(in: .whitespaces)
                    if rest.isEmpty {
                        inAuthBlock = true
                    } else {
                        config.authentication = parseInlineList(rest)
                    }
                    continue
                }
            } else if inAuthBlock, trimmed.hasPrefix("-") {
                let item = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                let unquoted = unquote(item)
                if !unquoted.isEmpty { config.authentication.append(unquoted) }
            }
        }
        return config
    }

    private static func value(after key: String, in line: String) -> String? {
        guard line.hasPrefix(key) else { return nil }
        let raw = line.dropFirst(key.count).trimmingCharacters(in: .whitespaces)
        return raw.isEmpty ? nil : unquote(raw)
    }

    /// 支持 `["a:b"]` / `['a:b']` / `[a:b]` / 单个值。
    private static func parseInlineList(_ raw: String) -> [String] {
        var text = raw
        if text.hasPrefix("[") { text.removeFirst() }
        if text.hasSuffix("]") { text.removeLast() }
        return text.split(separator: ",")
            .map { unquote($0.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.isEmpty }
    }

    private static func unquote(_ raw: String) -> String {
        var text = raw
        while let first = text.first, first == "\"" || first == "'" {
            text.removeFirst()
        }
        while let last = text.last, last == "\"" || last == "'" {
            text.removeLast()
        }
        return text
    }
}

/// 生成给手机/其它设备用的 Clash profile：只做「链式转发」，把流量交给本机混合端口。
enum ClashProfileBuilder {
    static func build(host: String,
                      config: ClashRuntimeConfig,
                      now: Date = Date()) -> String {
        let port = config.mixedPort > 0 ? config.mixedPort : 7897
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let generatedAt = formatter.string(from: now)

        var authBlock = ""
        var authNote = "无认证"
        if let pair = config.authenticationPair {
            authBlock = "\n    username: \"\(pair.user)\"\n    password: \"\(pair.password)\""
            authNote = "需要账号密码（已写入本配置）"
        }

        return """
        # ============================================================
        # 由 MacAppControlDeck「Clash 接入」生成
        # 生成时间: \(generatedAt)
        #
        # 用途: 把这个设备的上网流量交给局域网内的 Mac，由 Mac 上的 Clash 出口转发。
        # 代理链路: 本机 Clash --(局域网 HTTP/SOCKS5 混合代理)--> \(host):\(port) --> Mac 节点出口
        #
        #   Mac 局域网地址 : \(host)   (地址变了就重新扫码, 本配置不缓存)
        #   Mac 混合端口   : \(port)   (mixed-port, HTTP 与 SOCKS5 同端口)
        #   局域网认证     : \(authNote)
        #
        # 导入方式:
        #   - FlClash / ClashMetaForAndroid: 配置 -> 新建 -> 扫码导入订阅
        #   - Clash Verge(桌面): 配置 -> 新建 -> 从本地文件导入
        #   - 导入后在代理组选 "Mac-LAN", 打开系统代理即可
        #
        # 注意:
        #   1. 设备必须与 Mac 在同一局域网; 走移动数据不可达。
        #   2. 这是链式代理, 真正的出口节点由 Mac 上 Clash 当前选中的节点决定,
        #      本配置不含任何机场节点。
        # ============================================================

        # 本机客户端本地监听端口(与 Mac 无关, 保持默认即可)
        mixed-port: 7890
        allow-lan: false
        mode: rule
        log-level: info
        ipv6: false

        proxies:
          - name: "Mac-LAN"
            type: http
            server: \(host)
            port: \(port)\(authBlock)

        proxy-groups:
          - name: PROXY
            type: select
            proxies:
              - Mac-LAN
              - DIRECT

        rules:
          - GEOIP,CN,DIRECT
          - MATCH,PROXY
        """
    }
}
