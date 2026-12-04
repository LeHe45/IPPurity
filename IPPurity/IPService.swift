import Foundation

enum IPError: LocalizedError {
    case invalidIP
    case network(Error)
    case api(String)
    case noData

    var errorDescription: String? {
        switch self {
        case .invalidIP: return "err.invalid".localized(AppLanguage.current)
        case .network(let e): return String(format: "err.network".localized(AppLanguage.current), e.localizedDescription)
        case .api(let m): return m
        case .noData: return "err.nodata".localized(AppLanguage.current)
        }
    }
}

// MARK: - ipwho.is（HTTPS，免 Key）：地理 + ASN
private struct IPWhoResponse: Decodable {
    let ip: String?
    let success: Bool?
    let country: String?
    let country_code: String?
    let region: String?
    let city: String?
    let postal: String?
    let latitude: Double?
    let longitude: Double?
    let timezone: Timezone?
    let connection: Connection?
    struct Timezone: Decodable { let id: String? }
    struct Connection: Decodable { let asn: Int?; let org: String?; let isp: String? }
}

// MARK: - ip-api.com（免费）：代理 / 机房 / 移动检测
private struct IPApiResponse: Decodable {
    let status: String?
    let message: String?
    let country: String?
    let countryCode: String?
    let regionName: String?
    let city: String?
    let zip: String?
    let lat: Double?
    let lon: Double?
    let timezone: String?
    let isp: String?
    let org: String?
    let `as`: String?
    let mobile: Bool?
    let proxy: Bool?
    let hosting: Bool?
    let query: String?
}

// MARK: - ipinfo.io（HTTPS，免 Key 免费档）：第三源，用于多源比对
private struct IPInfoResponse: Decodable {
    let ip: String?
    let city: String?
    let region: String?
    let country: String?
    let loc: String?
    let org: String?
    let postal: String?
    let timezone: String?
}

@MainActor
final class IPChecker: ObservableObject {
    @Published var report: IPReport?
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// 自动检测的内联状态（“正在检测…”）：自动检测进行中或失败时显示，
    /// 绝不经过 errorMessage / 阻塞弹窗；手动检测开始或成功时清掉
    @Published var autoStatusMessage: String?
    @Published var history: [IPReport] = []
    /// 三源原始数据（多源比对页用，不进历史记录）
    @Published var sourceBreakdown: SourceBreakdown?

    private let historyKey = "IPPurity.history.v1"
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    init() { loadHistory() }

    /// 实时循环的目标：nil = 本机 IP，有值 = 该 IP（查哪个就跟测哪个）
    private var liveTargetIP: String?
    private var liveIPTask: Task<Void, Never>?
    /// 本机/指定 IP 每 60 秒静默刷新一次（只在前台跑；按每天前台 2 小时算约 120 次/天，免费接口额度够用）
    private let liveIPInterval: UInt64 = 60_000_000_000

    var isLiveIP: Bool { liveIPTask != nil }

    /// 启动 IP 实时循环（幂等：已在跑就不重复启动）
    func startLiveIP() {
        guard liveIPTask == nil else { return }
        liveIPTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: self.liveIPInterval)
                if Task.isCancelled { break }
                await self.refreshTargetQuietly()
            }
        }
    }

    func stopLiveIP() {
        liveIPTask?.cancel()
        liveIPTask = nil
    }

    /// 静默刷新当前目标：不闪加载态、不弹错、失败保留上次结果；手动检测进行中时跳过
    private func refreshTargetQuietly() async {
        guard !isLoading else { return }
        do {
            let result = try await fetchReport(ip: liveTargetIP)
            report = result
            addToHistory(result)
        } catch {
            // 网络抖动等失败时保留上次结果，不打扰用户
        }
    }

    /// - showAlert = true（默认）：手动检测，失败时 errorMessage 弹阻塞弹窗
    /// - showAlert = false：自动检测（刚打开 / 回到前台），失败永不弹窗，
    ///   只留内联“正在检测…”状态并静默重试，保留上次结果
    func check(ip: String?, showAlert: Bool = true) async {
        let target = (ip ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !target.isEmpty && !Self.isValidIP(target) {
            errorMessage = "err.invalid".localized(AppLanguage.current)
            return
        }
        // 实时循环跟随当前查的 IP：输了厂商 IP 就持续测它，点本机 IP 就回到本机
        liveTargetIP = target.isEmpty ? nil : target
        isLoading = true
        errorMessage = nil
        if showAlert {
            autoStatusMessage = nil
        } else {
            autoStatusMessage = "auto.detecting".localized(AppLanguage.current)
        }
        defer { isLoading = false }
        do {
            let result: IPReport
            if showAlert {
                result = try await fetchReport(ip: target.isEmpty ? nil : target)
            } else {
                result = try await fetchReportWithRetry(ip: target.isEmpty ? nil : target)
            }
            report = result
            addToHistory(result)
            autoStatusMessage = nil
        } catch {
            if showAlert {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            } else {
                // 自动检测失败：不弹阻塞弹窗，只留内联状态；
                // 60 秒静默刷新循环会继续重试，保留上次结果
                autoStatusMessage = "auto.detecting".localized(AppLanguage.current)
            }
        }
    }

    func checkMyIP(showAlert: Bool = true) async { await check(ip: nil, showAlert: showAlert) }

    // MARK: - 三源并行查询
    /// 自动重试时交替换源：第 1 次三源并行，第 2 次只走 ipwho.is（HTTPS），
    /// 第 3 次只走 ip-api.com；任一源有数据即算成功，不直接判“不是”
    private enum FetchSource {
        case all, whoOnly, apiOnly
        var includesWho: Bool { self != .apiOnly }
        var includesApi: Bool { self != .whoOnly }
        var includesInfo: Bool { self == .all }
    }

    /// 自动检测专用：最多 3 次，退避 1 秒 / 2 秒，来源按 all → whoOnly → apiOnly 交替
    private func fetchReportWithRetry(ip: String?) async throws -> IPReport {
        let sources: [FetchSource] = [.all, .whoOnly, .apiOnly]
        var lastError: Error = IPError.noData
        for (index, source) in sources.enumerated() {
            do {
                return try await fetchReport(ip: ip, source: source)
            } catch {
                lastError = error
                if index < sources.count - 1 {
                    try? await Task.sleep(nanoseconds: UInt64(index + 1) * 1_000_000_000)
                }
            }
        }
        throw lastError
    }

    /// 单源查询：失败返回 nil（不抛错），调用方按“任一源有数据即成功”汇总
    private func fetchWho(_ url: URL, enabled: Bool) async -> IPWhoResponse? {
        guard enabled else { return nil }
        do {
            let (data, _) = try await session.data(from: url)
            return try JSONDecoder().decode(IPWhoResponse.self, from: data)
        } catch { return nil }
    }

    private func fetchApi(_ url: URL, enabled: Bool) async -> IPApiResponse? {
        guard enabled else { return nil }
        do {
            let (data, _) = try await session.data(from: url)
            return try JSONDecoder().decode(IPApiResponse.self, from: data)
        } catch {
            // ip-api.com 偶发超时/失败时重试一次，避免“不知道”被当成“不是”；
            // 两次都失败时 api 保持 nil，后续按启发式判断，不直接判“不是”
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                let (data, _) = try await session.data(from: url)
                return try JSONDecoder().decode(IPApiResponse.self, from: data)
            } catch { return nil }
        }
    }

    private func fetchInfo(_ url: URL, enabled: Bool) async -> IPInfoResponse? {
        guard enabled else { return nil }
        do {
            let (data, _) = try await session.data(from: url)
            return try JSONDecoder().decode(IPInfoResponse.self, from: data)
        } catch { return nil }
    }

    private func fetchReport(ip: String?, source: FetchSource = .all) async throws -> IPReport {
        let whoURL = URL(string: ip.map { "https://ipwho.is/\($0)" } ?? "https://ipwho.is/")!
        let apiFields = "status,message,country,countryCode,regionName,city,zip,lat,lon,timezone,isp,org,as,mobile,proxy,hosting,query"
        let apiURL = URL(string: ip.map { "http://ip-api.com/json/\($0)?fields=\(apiFields)" } ?? "http://ip-api.com/json/?fields=\(apiFields)")!
        let infoURL = URL(string: ip.map { "https://ipinfo.io/\($0)/json" } ?? "https://ipinfo.io/json")!

        async let whoResult = fetchWho(whoURL, enabled: source.includesWho)
        async let apiResult = fetchApi(apiURL, enabled: source.includesApi)
        async let infoResult = fetchInfo(infoURL, enabled: source.includesInfo)

        let who = await whoResult
        let api = await apiResult
        let info = await infoResult

        guard who != nil || api != nil else { throw IPError.noData }
        if let api, api.status == "fail" { throw IPError.api(api.message ?? "查询失败") }
        if let who, who.success == false { throw IPError.api("查询失败") }

        // 三源原始数据：比对页并排展示，口径不一致时以既定规则（isDatacenter）取统一结论
        let infoCoords = info?.loc?.split(separator: ",").compactMap { Double($0) }
        let infoLat = infoCoords?.first
        let infoLon: Double? = {
            guard let coords = infoCoords, coords.count == 2 else { return nil }
            return coords[1]
        }()
        sourceBreakdown = SourceBreakdown(
            who: SourceFields(
                country: who?.country ?? "-",
                region: who?.region ?? "-",
                city: who?.city ?? "-",
                asn: who?.connection.flatMap { $0.asn.map { "AS\($0)" } } ?? "-",
                isp: who?.connection?.isp ?? who?.connection?.org ?? "-",
                latitude: who?.latitude,
                longitude: who?.longitude
            ),
            api: SourceFields(
                country: api?.country ?? "-",
                region: api?.regionName ?? "-",
                city: api?.city ?? "-",
                asn: api?.as ?? "-",
                isp: api?.isp ?? "-",
                latitude: api?.lat,
                longitude: api?.lon
            ),
            info: SourceFields(
                country: info?.country ?? "-",
                region: info?.region ?? "-",
                city: info?.city ?? "-",
                asn: info?.org ?? "-",
                isp: info?.org ?? "-",
                latitude: infoLat,
                longitude: infoLon
            )
        )

        let asnText = who?.connection.flatMap { conn in conn.asn.map { "AS\($0)" } } ?? api?.as ?? "-"
        let ipString = who?.ip ?? api?.query ?? info?.ip ?? ip ?? "未知"
        return IPReport(
            ip: ipString,
            country: who?.country ?? api?.country ?? info?.country ?? "-",
            countryCode: who?.country_code ?? api?.countryCode ?? info?.country ?? "",
            region: who?.region ?? api?.regionName ?? info?.region ?? "-",
            city: who?.city ?? api?.city ?? info?.city ?? "-",
            zip: who?.postal ?? api?.zip ?? info?.postal ?? "-",
            latitude: who?.latitude ?? api?.lat ?? infoLat,
            longitude: who?.longitude ?? api?.lon ?? infoLon,
            timezone: who?.timezone?.id ?? api?.timezone ?? info?.timezone ?? "-",
            isp: who?.connection?.isp ?? api?.isp ?? info?.org ?? "-",
            org: who?.connection?.org ?? api?.org ?? info?.org ?? "-",
            asn: asnText,
            isProxy: api?.proxy ?? false,
            isHosting: api?.hosting ?? false,
            isMobile: api?.mobile ?? false,
            checkedAt: Date()
        )
    }

    // MARK: - 历史记录（UserDefaults）
    private func addToHistory(_ result: IPReport) {
        history.removeAll { $0.ip == result.ip }
        history.insert(result, at: 0)
        if history.count > 20 { history = Array(history.prefix(20)) }
        saveHistory()
    }

    func removeHistory(at offsets: IndexSet) {
        history.remove(atOffsets: offsets)
        saveHistory()
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: historyKey),
              let list = try? JSONDecoder().decode([IPReport].self, from: data) else { return }
        history = list
    }

    // MARK: - IP 格式校验
    static func isValidIP(_ s: String) -> Bool {
        if s.contains(":") {
            // IPv6：只含十六进制、冒号、点
            let allowed = CharacterSet(charactersIn: "0123456789abcdefABCDEF:.%")
            return s.unicodeScalars.allSatisfy { allowed.contains($0) }
                && s.filter { $0 == ":" }.count >= 2
        }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { p in
            !p.isEmpty && p.count <= 3 && p.allSatisfy(\.isNumber) && (Int(p) ?? 256) <= 255
        }
    }
}
