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

@MainActor
final class IPChecker: ObservableObject {
    @Published var report: IPReport?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var history: [IPReport] = []

    private let historyKey = "IPPurity.history.v1"
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    init() { loadHistory() }

    func check(ip: String?) async {
        let target = (ip ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !target.isEmpty && !Self.isValidIP(target) {
            errorMessage = "err.invalid".localized(AppLanguage.current)
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await fetchReport(ip: target.isEmpty ? nil : target)
            report = result
            addToHistory(result)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func checkMyIP() async { await check(ip: nil) }

    // MARK: - 双源并行查询
    private func fetchReport(ip: String?) async throws -> IPReport {
        let whoURL = URL(string: ip.map { "https://ipwho.is/\($0)" } ?? "https://ipwho.is/")!
        let apiFields = "status,message,country,countryCode,regionName,city,zip,lat,lon,timezone,isp,org,as,mobile,proxy,hosting,query"
        let apiURL = URL(string: ip.map { "http://ip-api.com/json/\($0)?fields=\(apiFields)" } ?? "http://ip-api.com/json/?fields=\(apiFields)")!

        async let whoData = session.data(from: whoURL)
        async let apiData = session.data(from: apiURL)

        var who: IPWhoResponse?
        var api: IPApiResponse?
        do {
            let (data, _) = try await whoData
            who = try JSONDecoder().decode(IPWhoResponse.self, from: data)
        } catch { who = nil }
        do {
            let (data, _) = try await apiData
            api = try JSONDecoder().decode(IPApiResponse.self, from: data)
        } catch {
            // ip-api.com 偶发超时/失败时重试一次，避免“不知道”被当成“不是”；
            // 两次都失败时 api 保持 nil，后续按启发式判断，不直接判“不是”
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                let (data, _) = try await session.data(from: apiURL)
                api = try JSONDecoder().decode(IPApiResponse.self, from: data)
            } catch { api = nil }
        }

        guard who != nil || api != nil else { throw IPError.noData }
        if let api, api.status == "fail" { throw IPError.api(api.message ?? "查询失败") }
        if let who, who.success == false { throw IPError.api("查询失败") }

        let asnText = who?.connection.flatMap { conn in conn.asn.map { "AS\($0)" } } ?? api?.as ?? "-"
        let ipString = who?.ip ?? api?.query ?? ip ?? "未知"
        return IPReport(
            ip: ipString,
            country: who?.country ?? api?.country ?? "-",
            countryCode: who?.country_code ?? api?.countryCode ?? "",
            region: who?.region ?? api?.regionName ?? "-",
            city: who?.city ?? api?.city ?? "-",
            zip: who?.postal ?? api?.zip ?? "-",
            latitude: who?.latitude ?? api?.lat,
            longitude: who?.longitude ?? api?.lon,
            timezone: who?.timezone?.id ?? api?.timezone ?? "-",
            isp: who?.connection?.isp ?? api?.isp ?? "-",
            org: who?.connection?.org ?? api?.org ?? "-",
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
