import Foundation
import Network
import Darwin
import CFNetwork

// MARK: - 探测结果（所有网络检测共用）
enum ProbeStatus: Equatable {
    case pending    // 还没测
    case testing    // 正在测
    case ok         // 通了
    case restricted // 服务器回了，但拒绝/拦截了（403/429/5xx）
    case timeout    // 超时，没回音
    case failed     // 其他错误

    var isDone: Bool {
        switch self {
        case .pending, .testing: return false
        default: return true
        }
    }

    /// 服务器有没有回话（通了或被拦都算“回话了”，只有超时/失败算没回话）
    var responded: Bool {
        switch self {
        case .ok, .restricted: return true
        default: return false
        }
    }
}

/// 一次 HTTP 探测的结果
struct HTTPProbeOutcome {
    let status: ProbeStatus
    let statusCode: Int?
    let latencyMs: Int?
    /// 正文里有没有出现人机验证/拦截页的特征词
    let challenged: Bool
}

// MARK: - Duration 没有 .milliseconds 属性，用 components 自己算整毫秒
extension Duration {
    /// 整毫秒数（向下取整）
    var milliseconds: Int {
        let c = components
        return Int(c.seconds * 1000 + c.attoseconds / 1_000_000_000_000_000)
    }
}

// MARK: - 通用超时包装：操作和计时赛跑，超时返回 nil
func withTimeout<T>(seconds: Double, operation: @escaping @Sendable () async -> T) async -> T? {
    await withTaskGroup(of: T?.self) { group in
        group.addTask { await operation() }
        group.addTask {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            return nil
        }
        let first = await group.next()
        group.cancelAll()
        return first ?? nil
    }
}

// MARK: - HTTP 探测（HEAD：只拿响应头，轻量）
func httpHeadProbe(url: URL, timeout: TimeInterval = 6) async -> HTTPProbeOutcome {
    var request = URLRequest(url: url, timeoutInterval: timeout)
    request.httpMethod = "HEAD"
    request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
    request.setValue("*/*", forHTTPHeaderField: "Accept")
    let session = URLSession(configuration: .ephemeral)
    let start = ContinuousClock.now
    do {
        let (_, response) = try await session.data(for: request)
        let ms = Int(start.duration(to: .now).milliseconds)
        guard let http = response as? HTTPURLResponse else {
            return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
        }
        return HTTPProbeOutcome(status: statusFor(code: http.statusCode), statusCode: http.statusCode, latencyMs: ms, challenged: false)
    } catch let e as URLError {
        if e.code == .timedOut {
            return HTTPProbeOutcome(status: .timeout, statusCode: nil, latencyMs: nil, challenged: false)
        }
        return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
    } catch {
        return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
    }
}

// MARK: - 连通性探测（HEAD 优先，被拒/不支持/超时时回退 GET Range）
// 实测结论（2026-12-05 curl 验证）：
// - 微信 wechat.com 回 301 跳到 www.wechat.com，后者把 HEAD 请求直接挂起直到超时，GET 正常回 302；
// - 知乎 HEAD 回 405、小米 HEAD 回 403、小红书 HEAD 回 404，GET 全部正常回 200/301；
// 所以 HEAD 一次不过就改用 GET（Range: bytes=0-0，只取首字节）再测一次，不要把 HEAD 被拒当成站不通。
func httpConnectivityProbe(url: URL, preferGET: Bool, headTimeout: TimeInterval = 8, getTimeout: TimeInterval = 10) async -> (outcome: HTTPProbeOutcome, prefersGET: Bool) {
    if preferGET {
        let get = await httpRangeProbe(url: url, timeout: getTimeout)
        return (get, get.status.responded)
    }
    let head = await httpHeadProbe(url: url, timeout: headTimeout)
    if head.status == .ok { return (head, false) }
    // HEAD 被拒（405/403/404/429/5xx）或超时都回退 GET 再试一次
    let get = await httpRangeProbe(url: url, timeout: getTimeout)
    return (get, get.status.responded)
}

/// GET Range 探测：只取首字节，轻量；206/200 都算通
func httpRangeProbe(url: URL, timeout: TimeInterval = 10) async -> HTTPProbeOutcome {
    var request = URLRequest(url: url, timeoutInterval: timeout)
    request.httpMethod = "GET"
    request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
    request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
    request.setValue("*/*", forHTTPHeaderField: "Accept")
    let session = URLSession(configuration: .ephemeral)
    let start = ContinuousClock.now
    do {
        let (_, response) = try await session.data(for: request)
        let ms = Int(start.duration(to: .now).milliseconds)
        guard let http = response as? HTTPURLResponse else {
            return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
        }
        return HTTPProbeOutcome(status: statusFor(code: http.statusCode), statusCode: http.statusCode, latencyMs: ms, challenged: false)
    } catch let e as URLError {
        if e.code == .timedOut {
            return HTTPProbeOutcome(status: .timeout, statusCode: nil, latencyMs: nil, challenged: false)
        }
        return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
    } catch {
        return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
    }
}

// MARK: - HTTP 探测（GET：拿正文前 8KB，判断是不是拦截页）
func httpGetProbe(url: URL, timeout: TimeInterval = 10) async -> HTTPProbeOutcome {
    var request = URLRequest(url: url, timeoutInterval: timeout)
    request.httpMethod = "GET"
    request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
    request.setValue("text/html,application/xhtml+xml,*/*", forHTTPHeaderField: "Accept")
    request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
    let session = URLSession(configuration: .ephemeral)
    let start = ContinuousClock.now
    do {
        let (data, response) = try await session.data(for: request)
        let ms = Int(start.duration(to: .now).milliseconds)
        guard let http = response as? HTTPURLResponse else {
            return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
        }
        let head = String(data: data.prefix(8192), encoding: .utf8) ?? ""
        let challenged = http.statusCode == 403
            || head.contains("Attention Required")
            || head.contains("Just a moment")
            || head.contains("cf-challenge")
            || head.contains("Verify you are human")
            || head.contains("are you a robot")
        return HTTPProbeOutcome(status: statusFor(code: http.statusCode), statusCode: http.statusCode, latencyMs: ms, challenged: challenged)
    } catch let e as URLError {
        if e.code == .timedOut {
            return HTTPProbeOutcome(status: .timeout, statusCode: nil, latencyMs: nil, challenged: false)
        }
        return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
    } catch {
        return HTTPProbeOutcome(status: .failed, statusCode: nil, latencyMs: nil, challenged: false)
    }
}

private func statusFor(code: Int) -> ProbeStatus {
    switch code {
    case 200...399, 401: return .ok
    case 403, 429: return .restricted
    case 400...499: return .restricted
    case 500...599: return .restricted
    default: return .failed
    }
}

// MARK: - TCP 端口探测（NWConnection）
func tcpProbe(host: String, port: UInt16, timeout: TimeInterval = 5) async -> (open: Bool, latencyMs: Int?) {
    await withTimeout(seconds: timeout) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(Bool, Int?), Never>) in
            let connection = NWConnection(
                host: NWEndpoint.Host(host),
                port: NWEndpoint.Port(rawValue: port) ?? .https,
                using: .tcp
            )
            let start = ContinuousClock.now
            var resumed = false
            @Sendable func finish(_ result: (Bool, Int?)) {
                guard !resumed else { return }
                resumed = true
                connection.cancel()
                continuation.resume(returning: result)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let ms = Int(start.duration(to: .now).milliseconds)
                    finish((true, ms))
                case .failed:
                    finish((false, nil))
                case .cancelled:
                    finish((false, nil))
                default:
                    break
                }
            }
            connection.start(queue: .global(qos: .userInitiated))
        }
    } ?? (false, nil)
}

// MARK: - STUN 探测（RFC 5389 Binding Request，手写，不依赖第三方库）
/// 向 STUN 服务器发一个 Binding Request，返回它看到的本机出口 IP。
/// 返回 nil 表示没收到回应（UDP 不通或超时）。
func stunProbe(host: String, port: UInt16 = 3478, timeout: TimeInterval = 5) async -> (mappedIP: String?, latencyMs: Int?) {
    await withTimeout(seconds: timeout) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(String?, Int?), Never>) in
            // Binding Request：类型 0x0001，长度 0，魔数 0x2112A442 + 12 字节随机事务 ID
            var header = [UInt8](repeating: 0, count: 20)
            header[0] = 0x00; header[1] = 0x01
            header[2] = 0x00; header[3] = 0x00
            header[4] = 0x21; header[5] = 0x12; header[6] = 0xA4; header[7] = 0x42
            for i in 8..<20 { header[i] = UInt8.random(in: 0...255) }
            let request = Data(header)

            let connection = NWConnection(
                host: NWEndpoint.Host(host),
                port: NWEndpoint.Port(rawValue: port) ?? NWEndpoint.Port(rawValue: 3478)!,
                using: .udp
            )
            let start = ContinuousClock.now
            var resumed = false
            func finish(_ result: (String?, Int?)) {
                guard !resumed else { return }
                resumed = true
                connection.cancel()
                continuation.resume(returning: result)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.send(content: request, completion: .contentProcessed { _ in })
                    connection.receiveMessage { data, _, _, _ in
                        guard let data = data, data.count >= 20 else {
                            finish((nil, nil))
                            return
                        }
                        let ms = Int(start.duration(to: .now).milliseconds)
                        finish((parseStunMappedIP(data), ms))
                    }
                case .failed, .cancelled:
                    finish((nil, nil))
                default:
                    break
                }
            }
            connection.start(queue: .global(qos: .userInitiated))
        }
    } ?? (nil, nil)
}

/// 解析 STUN 成功响应里的 XOR-MAPPED-ADDRESS（0x0020），拿不到就试 MAPPED-ADDRESS（0x0001）
private func parseStunMappedIP(_ data: Data) -> String? {
    guard data.count >= 20, data[0] == 0x01, data[1] == 0x01 else { return nil }
    // 魔数（响应头第 4-7 字节）
    let cookie: UInt32 = 0x2112A442
    var offset = 20
    while offset + 4 <= data.count {
        let type = UInt16(data[offset]) << 8 | UInt16(data[offset + 1])
        let length = Int(UInt16(data[offset + 2]) << 8 | UInt16(data[offset + 3]))
        let valueStart = offset + 4
        guard valueStart + length <= data.count else { return nil }
        if type == 0x0020, length >= 8, data[valueStart + 1] == 0x01 {
            // XOR-MAPPED-ADDRESS：地址与魔数异或
            let raw = data[valueStart + 4..<valueStart + 8]
            var bytes: [UInt8] = []
            let cookieBytes: [UInt8] = [
                UInt8((cookie >> 24) & 0xFF), UInt8((cookie >> 16) & 0xFF),
                UInt8((cookie >> 8) & 0xFF), UInt8(cookie & 0xFF),
            ]
            for i in 0..<4 { bytes.append(raw[raw.startIndex + i] ^ cookieBytes[i]) }
            return bytes.map(String.init).joined(separator: ".")
        }
        if type == 0x0001, length >= 8, data[valueStart + 1] == 0x01 {
            let raw = data[valueStart + 4..<valueStart + 8]
            return raw.map { String($0) }.joined(separator: ".")
        }
        // 属性按 4 字节对齐
        offset = valueStart + ((length + 3) / 4 * 4)
    }
    return nil
}

// MARK: - DNSBL 查询（getaddrinfo 直接解析反查域名，命中返回 127.0.0.x）
enum DNSBLResult {
    case listed
    case clean
    case failed
}

func dnsblCheck(ip: String, zone: String) async -> DNSBLResult {
    guard ip.split(separator: ".").count == 4 else { return .failed } // 只支持 IPv4
    let reversed = ip.split(separator: ".").reversed().joined(separator: ".")
    let host = "\(reversed).\(zone)"
    let resolved = await withTimeout(seconds: 6) {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool?, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                var hints = addrinfo()
                hints.ai_family = AF_UNSPEC
                hints.ai_socktype = SOCK_STREAM
                var res: UnsafeMutablePointer<addrinfo>?
                let err = getaddrinfo(host, nil, &hints, &res)
                if err == 0 {
                    if res != nil { freeaddrinfo(res) }
                    continuation.resume(returning: true)
                } else if err == EAI_NONAME {
                    continuation.resume(returning: false)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
    switch resolved {
    case true: return .listed
    case false: return .clean
    case nil: return .failed
    case .some(_): return .failed // 内层 nil：getaddrinfo 出错（非 EAI_NONAME），不是“未列入”
    }
}

// MARK: - 系统解析 vs DoH 解析（DNS 一致性）
/// 系统解析器解析 example.com（单 IP，稳定，适合做对照）
func systemResolve(host: String) async -> [String] {
    await withTimeout(seconds: 6) {
        await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                var hints = addrinfo()
                hints.ai_family = AF_INET
                hints.ai_socktype = SOCK_STREAM
                var res: UnsafeMutablePointer<addrinfo>?
                guard getaddrinfo(host, nil, &hints, &res) == 0, let first = res else {
                    continuation.resume(returning: [])
                    return
                }
                var ips: [String] = []
                var cursor: UnsafeMutablePointer<addrinfo>? = first
                while let node = cursor {
                    if let addr = node.pointee.ai_addr {
                        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        let sin = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                        var sinCopy = sin
                        if inet_ntop(AF_INET, &sinCopy, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil {
                            ips.append(String(cString: buffer))
                        }
                    }
                    cursor = node.pointee.ai_next
                }
                freeaddrinfo(first)
                continuation.resume(returning: ips)
            }
        }
    } ?? []
}

enum DohServer {
    case cloudflare
    case google

    var url: (String) -> URL? {
        switch self {
        case .cloudflare:
            return { host in URL(string: "https://cloudflare-dns.com/dns-query?name=\(host)&type=A") }
        case .google:
            return { host in URL(string: "https://dns.google/resolve?name=\(host)&type=1") }
        }
    }
}

private struct DohAnswer: Decodable {
    let Answer: [DohRecord]?
    struct DohRecord: Decodable { let data: String? }
}

/// DoH 解析 example.com，返回解析到的 IP 列表
func dohResolve(host: String, server: DohServer) async -> [String] {
    guard let url = server.url(host) else { return [] }
    var request = URLRequest(url: url, timeoutInterval: 8)
    request.setValue("application/dns-json", forHTTPHeaderField: "Accept")
    do {
        let (data, _) = try await URLSession(configuration: .ephemeral).data(for: request)
        let decoded = try JSONDecoder().decode(DohAnswer.self, from: data)
        return (decoded.Answer ?? []).compactMap { $0.data }.filter { $0.split(separator: ".").count == 4 }
    } catch {
        return []
    }
}

// MARK: - VPN / 代理配置检测（本机接口与系统代理设置）
/// 是否有 VPN 隧道接口（utun / ppp）
func vpnInterfaceActive() -> Bool {
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return false }
    defer { freeifaddrs(first) }
    var cursor: UnsafeMutablePointer<ifaddrs>? = first
    while let node = cursor {
        let name = String(cString: node.pointee.ifa_name)
        if name.hasPrefix("utun") || name.hasPrefix("ppp") { return true }
        cursor = node.pointee.ifa_next
    }
    return false
}

/// 系统代理设置里是否配了 HTTP / HTTPS / SOCKS 代理
func proxyConfigured() -> Bool {
    guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] else {
        return false
    }
    for key in [kCFNetworkProxiesHTTPProxy as String,
                "HTTPSProxy",
                "SOCKSProxy"] {
        if let host = settings[key] as? String, !host.isEmpty { return true }
    }
    return false
}

// MARK: - Cloudflare trace（官方 cdn-cgi/trace 接口）
struct CloudflareTrace {
    let ip: String
    let colo: String
    let loc: String
    let warp: String
    let httpVersion: String
    let tlsVersion: String
    let latencyMs: Int?

    /// 节点代码（机场三字码）翻译成城市，我自己的对照表
    var coloCity: String {
        CloudflareTrace.coloCities[colo] ?? colo
    }

    static let coloCities: [String: String] = [
        "HKG": "香港", "NRT": "东京", "SIN": "新加坡", "LAX": "洛杉矶", "SJC": "圣何塞",
        "IAD": "华盛顿", "FRA": "法兰克福", "LHR": "伦敦", "SYD": "悉尼", "ICN": "首尔",
        "TPE": "台北", "BKK": "曼谷", "BOM": "孟买", "AMS": "阿姆斯特丹", "CDG": "巴黎",
        "MAD": "马德里", "GRU": "圣保罗", "JNB": "约翰内斯堡", "DXB": "迪拜", "DOH": "多哈",
        "KIX": "大阪", "SEA": "西雅图", "ORD": "芝加哥", "DFW": "达拉斯", "MIA": "迈阿密",
        "YYZ": "多伦多", "MEL": "墨尔本", "AKL": "奥克兰", "DEL": "德里", "CGK": "雅加达",
        "MNL": "马尼拉", "HAN": "河内", "KUL": "吉隆坡", "ZRH": "苏黎世", "VIE": "维也纳",
        "CPH": "哥本哈根", "ARN": "斯德哥尔摩", "OSL": "奥斯陆", "HEL": "赫尔辛基", "DUB": "都柏林",
        "EWR": "纽约", "BOS": "波士顿", "ATL": "亚特兰大", "DEN": "丹佛", "PHX": "菲尼克斯",
    ]
}

func fetchCloudflareTrace() async -> CloudflareTrace? {
    guard let url = URL(string: "https://www.cloudflare.com/cdn-cgi/trace") else { return nil }
    let start = ContinuousClock.now
    do {
        let (data, _) = try await URLSession(configuration: .ephemeral).data(from: url)
        let ms = Int(start.duration(to: .now).milliseconds)
        let text = String(data: data, encoding: .utf8) ?? ""
        var dict: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { dict[String(parts[0])] = String(parts[1]) }
        }
        guard let ip = dict["ip"], let colo = dict["colo"] else { return nil }
        return CloudflareTrace(
            ip: ip, colo: colo, loc: dict["loc"] ?? "-",
            warp: dict["warp"] ?? "off",
            httpVersion: dict["http"] ?? "-",
            tlsVersion: dict["tls"] ?? "-",
            latencyMs: ms
        )
    } catch {
        return nil
    }
}

// MARK: - EDNS 解析器出口（ip-api.com 的公开 EDNS 端点）
struct EDNSResult {
    let resolverIP: String
    let resolverGeo: String
}

func fetchEDNSResolver() async -> EDNSResult? {
    guard let url = URL(string: "https://edns.ip-api.com/json") else { return nil }
    do {
        let (data, _) = try await URLSession(configuration: .ephemeral).data(from: url)
        struct EDNSResponse: Decodable {
            let dns: DNS?
            struct DNS: Decodable { let geo: String?; let ip: String? }
        }
        let decoded = try JSONDecoder().decode(EDNSResponse.self, from: data)
        guard let ip = decoded.dns?.ip else { return nil }
        return EDNSResult(resolverIP: ip, resolverGeo: decoded.dns?.geo ?? "-")
    } catch {
        return nil
    }
}

// MARK: - RDAP 注册信息（rdap.org 引导重定向，公开免 Key）
struct RDAPResult {
    let cidr: String
    let orgName: String
    let abuseEmail: String?
    let country: String
}

func fetchRDAP(ip: String) async -> RDAPResult? {
    guard let url = URL(string: "https://rdap.org/ip/\(ip)") else { return nil }
    var request = URLRequest(url: url, timeoutInterval: 12)
    request.setValue("IPPurity/2.0", forHTTPHeaderField: "User-Agent")
    request.setValue("application/rdap+json", forHTTPHeaderField: "Accept")
    do {
        let (data, _) = try await URLSession(configuration: .ephemeral).data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var cidr = "-"
        if let cidrs = json["cidr0_cidrs"] as? [[String: Any]], let first = cidrs.first {
            if let p = first["v4prefix"] as? String, let l = first["length"] as? Int { cidr = "\(p)/\(l)" }
            else if let p = first["v6prefix"] as? String, let l = first["length"] as? Int { cidr = "\(p)/\(l)" }
        }
        var org = "-"
        var abuse: String?
        func scanEntities(_ entities: [[String: Any]]?) {
            guard let entities = entities else { return }
            for entity in entities {
                let roles = entity["roles"] as? [String] ?? []
                if let vcard = entity["vcardArray"] as? [Any], vcard.count >= 2,
                   let props = vcard[1] as? [[Any]] {
                    for prop in props {
                        guard prop.count >= 4,
                              let name = prop[0] as? String,
                              let value = prop[3] as? String else { continue }
                        if name == "fn", org == "-" { org = value }
                        if name == "email", roles.contains("abuse") { abuse = value }
                    }
                }
                scanEntities(entity["entities"] as? [[String: Any]])
            }
        }
        scanEntities(json["entities"] as? [[String: Any]])
        return RDAPResult(cidr: cidr, orgName: org, abuseEmail: abuse, country: json["country"] as? String ?? "-")
    } catch {
        return nil
    }
}
