import Foundation

/// 深度查询：多源比对、端口、黑名单、DNS 泄露、STUN、Cloudflare、RDAP、人机流量。
/// 每一项都是本机实测或公开免费接口返回的真实数据；做不出的显示“暂不支持”，不编数。
@MainActor
final class DeepQueryChecker: ObservableObject {
    @Published var comparison: [CompareRow] = []
    @Published var ports: [PortResult] = DeepQueryChecker.defaultPorts
    @Published var dnsbl: [DNSBLCheckResult] = DeepQueryChecker.defaultDNSBL
    @Published var resolverIP: String?
    @Published var resolverGeo: String?
    @Published var dnsConsistent: Bool?
    @Published var dnsChecked = false
    @Published var stunResults: [STUNCheckResult] = [
        STUNCheckResult(server: "stun.l.google.com"),
        STUNCheckResult(server: "stun.cloudflare.com"),
    ]
    @Published var stunVerdict: StunVerdict = .notRun
    @Published var cloudflare: CloudflareTrace?
    @Published var cloudflareChecked = false
    @Published var rdap: RDAPResult?
    @Published var rdapChecked = false
    @Published var vpnActive = false
    @Published var proxyOn = false
    @Published var traffic: TrafficKind?
    @Published var isRunning = false

    enum StunVerdict {
        case notRun
        case consistent   // UDP 出口与 TCP 出口一致
        case mismatch     // UDP 走了不同出口
        case unreachable  // UDP 不通，无法判断
    }

    /// 出站端口探测表（我自己的选端口：常用服务端口）
    static let defaultPorts: [PortResult] = [
        PortResult(host: "8.8.8.8", port: 53, label: "DNS"),
        PortResult(host: "8.8.8.8", port: 443, label: "HTTPS"),
        PortResult(host: "8.8.8.8", port: 80, label: "HTTP"),
        PortResult(host: "1.1.1.1", port: 443, label: "HTTPS"),
        PortResult(host: "1.1.1.1", port: 53, label: "DNS"),
        PortResult(host: "8.8.8.8", port: 22, label: "SSH"),
        PortResult(host: "8.8.8.8", port: 25, label: "SMTP"),
        PortResult(host: "8.8.8.8", port: 587, label: "SMTP 提交"),
        PortResult(host: "8.8.8.8", port: 465, label: "SMTPS"),
        PortResult(host: "8.8.8.8", port: 993, label: "IMAPS"),
        PortResult(host: "8.8.8.8", port: 995, label: "POP3S"),
        PortResult(host: "8.8.8.8", port: 143, label: "IMAP"),
        PortResult(host: "8.8.8.8", port: 110, label: "POP3"),
        PortResult(host: "8.8.8.8", port: 21, label: "FTP"),
        PortResult(host: "8.8.8.8", port: 3306, label: "MySQL"),
        PortResult(host: "8.8.8.8", port: 3389, label: "RDP"),
        PortResult(host: "8.8.8.8", port: 8080, label: "HTTP 备用"),
        PortResult(host: "8.8.8.8", port: 8443, label: "HTTPS 备用"),
    ]

    /// DNSBL 黑名单表（公开免费的 DNSBL，不用 Key）
    static let defaultDNSBL: [DNSBLCheckResult] = [
        DNSBLCheckResult(zone: "zen.spamhaus.org", label: "Spamhaus ZEN"),
        DNSBLCheckResult(zone: "bl.spamcop.net", label: "SpamCop"),
        DNSBLCheckResult(zone: "cbl.abuseat.org", label: "Abuseat CBL"),
        DNSBLCheckResult(zone: "dnsbl.dronebl.org", label: "DroneBL"),
    ]

    // MARK: - 多源比对（三个源的原始字段并排展示）
    func buildComparison(breakdown: SourceBreakdown?) {
        guard let b = breakdown else {
            comparison = []
            return
        }
        func coord(_ lat: Double?, _ lon: Double?) -> String {
            guard let lat = lat, let lon = lon else { return "-" }
            return String(format: "%.2f, %.2f", lat, lon)
        }
        comparison = [
            CompareRow(field: "deep.field.country", whoValue: b.who.country, apiValue: b.api.country, infoValue: b.info.country),
            CompareRow(field: "deep.field.region", whoValue: b.who.region, apiValue: b.api.region, infoValue: b.info.region),
            CompareRow(field: "deep.field.city", whoValue: b.who.city, apiValue: b.api.city, infoValue: b.info.city),
            CompareRow(field: "deep.field.asn", whoValue: b.who.asn, apiValue: b.api.asn, infoValue: b.info.asn),
            CompareRow(field: "deep.field.isp", whoValue: b.who.isp, apiValue: b.api.isp, infoValue: b.info.isp),
            CompareRow(field: "deep.field.coords", whoValue: coord(b.who.latitude, b.who.longitude), apiValue: coord(b.api.latitude, b.api.longitude), infoValue: coord(b.info.latitude, b.info.longitude)),
        ]
    }

    // MARK: - 人机流量启发式（我自己的规则，界面上写明是启发式）
    func buildTraffic(report: IPReport?) {
        guard let report = report else {
            traffic = nil
            return
        }
        if report.isProxy || report.isHosting {
            traffic = .machine
        } else if report.isMobile {
            traffic = .mixed
        } else {
            traffic = .human
        }
    }

    // MARK: - 全部检测
    func runAll(report: IPReport?, breakdown: SourceBreakdown?) async {
        guard !isRunning else { return }
        isRunning = true
        buildComparison(breakdown: breakdown)
        buildTraffic(report: report)
        vpnActive = vpnInterfaceActive()
        proxyOn = proxyConfigured()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.runPorts() }
            group.addTask { await self.runDNSBL(ip: report?.ip) }
            group.addTask { await self.runDNSLeak(egressCountry: report?.country) }
            group.addTask { await self.runSTUN(egressIP: report?.ip) }
            group.addTask { await self.runCloudflare() }
            group.addTask { await self.runRDAP(ip: report?.ip) }
        }
        isRunning = false
    }

    // MARK: - 端口
    func runPorts() async {
        for i in ports.indices {
            ports[i].status = .pending
            ports[i].latencyMs = nil
        }
        await withTaskGroup(of: Void.self) { group in
            for port in ports {
                group.addTask { await self.probePort(port) }
            }
        }
    }

    private func probePort(_ target: PortResult) async {
        guard let idx = ports.firstIndex(where: { $0.id == target.id }) else { return }
        ports[idx].status = .testing
        let (open, ms) = await tcpProbe(host: target.host, port: UInt16(target.port), timeout: 5)
        ports[idx].status = open ? .ok : .timeout
        ports[idx].latencyMs = ms
    }

    // MARK: - 黑名单
    func runDNSBL(ip: String?) async {
        guard let ip = ip, !ip.isEmpty else {
            for i in dnsbl.indices { dnsbl[i].result = .failed }
            return
        }
        for i in dnsbl.indices { dnsbl[i].result = .failed }
        await withTaskGroup(of: Void.self) { group in
            for check in dnsbl {
                group.addTask { await self.probeDNSBL(check, ip: ip) }
            }
        }
    }

    private func probeDNSBL(_ target: DNSBLCheckResult, ip: String) async {
        guard let idx = dnsbl.firstIndex(where: { $0.id == target.id }) else { return }
        dnsbl[idx].result = await dnsblCheck(ip: ip, zone: target.zone)
    }

    // MARK: - DNS 泄露：EDNS 解析器出口 + 系统/DoH 一致性
    func runDNSLeak(egressCountry: String?) async {
        dnsChecked = false
        resolverIP = nil
        resolverGeo = nil
        dnsConsistent = nil
        if let edns = await fetchEDNSResolver() {
            resolverIP = edns.resolverIP
            resolverGeo = edns.resolverGeo
        }
        // 对照：系统解析与 DoH 解析 example.com（单 IP，稳定）是否一致
        let sysIPs = Set(await systemResolve(host: "example.com"))
        let dohIPs = Set(await dohResolve(host: "example.com", server: .cloudflare))
        if !sysIPs.isEmpty, !dohIPs.isEmpty {
            dnsConsistent = !sysIPs.isDisjoint(with: dohIPs)
        } else {
            dnsConsistent = nil
        }
        dnsChecked = true
    }

    /// DNS 泄露结论：解析器地区与出口地区是否一致（我自己的判断规则）
    func dnsLeakVerdict(egressCountry: String?) -> DNSLeakVerdict {
        guard dnsChecked else { return .notRun }
        guard let geo = resolverGeo, let country = egressCountry else { return .unknown }
        // 解析器地理描述里含不含出口国家名
        if geo.localizedCaseInsensitiveContains(country) || country.localizedCaseInsensitiveContains(geo) {
            return .match
        }
        return .mismatch
    }

    enum DNSLeakVerdict {
        case notRun
        case match      // 解析器与出口同地区，未见泄露
        case mismatch   // 解析器与出口不同地区，可能泄露或分流
        case unknown    // 查不到，无法判断
    }

    // MARK: - STUN / WebRTC UDP 出口
    func runSTUN(egressIP: String?) async {
        stunVerdict = .notRun
        for i in stunResults.indices {
            stunResults[i].status = .pending
            stunResults[i].mappedIP = nil
            stunResults[i].latencyMs = nil
        }
        await withTaskGroup(of: Void.self) { group in
            for check in stunResults {
                group.addTask { await self.probeSTUN(check) }
            }
        }
        let mapped = stunResults.compactMap { $0.mappedIP }
        if mapped.isEmpty {
            stunVerdict = .unreachable
        } else if let egress = egressIP, !egress.isEmpty, mapped.allSatisfy({ $0 == egress }) {
            stunVerdict = .consistent
        } else if let egress = egressIP, !egress.isEmpty {
            stunVerdict = .mismatch
        } else {
            stunVerdict = .unreachable
        }
    }

    private func probeSTUN(_ target: STUNCheckResult) async {
        guard let idx = stunResults.firstIndex(where: { $0.id == target.id }) else { return }
        stunResults[idx].status = .testing
        let (ip, ms) = await stunProbe(host: target.server, timeout: 5)
        stunResults[idx].mappedIP = ip
        stunResults[idx].latencyMs = ms
        stunResults[idx].status = ip == nil ? .timeout : .ok
    }

    // MARK: - Cloudflare
    func runCloudflare() async {
        cloudflareChecked = false
        cloudflare = await fetchCloudflareTrace()
        cloudflareChecked = true
    }

    // MARK: - RDAP
    func runRDAP(ip: String?) async {
        rdapChecked = false
        rdap = nil
        if let ip = ip, !ip.isEmpty {
            rdap = await fetchRDAP(ip: ip)
        }
        rdapChecked = true
    }
}
