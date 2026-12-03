import Foundation
import SwiftUI

/// 一次 IP 纯度检测的完整报告
struct IPReport: Identifiable, Codable, Equatable {
    var id: String { ip }
    let ip: String
    let country: String
    let countryCode: String
    let region: String
    let city: String
    let zip: String
    let latitude: Double?
    let longitude: Double?
    let timezone: String
    let isp: String
    let org: String
    let asn: String
    let isProxy: Bool
    let isHosting: Bool
    let isMobile: Bool
    let checkedAt: Date

    // MARK: - 概率（界面唯一的数据来源）
    // 界面上的所有数字都从这三个概率算出来，同一份报告里不可能出现
    // 上面一个数、下面另一个数的情况。概率是估算值，不是实测统计。

    /// 机房概率：ip-api 明确报机房为 95；
    /// 没报但运营商 / ASN 像是云厂商 / 机房段为 80；否则 5
    var hostingProbability: Int {
        if isHosting { return 95 }
        if Self.looksLikeDatacenter(org: org, isp: isp, asn: asn) { return 80 }
        return 5
    }

    /// 代理概率：ip-api 报代理为 95，否则 5
    var proxyProbability: Int { isProxy ? 95 : 5 }

    /// 纯度概率：干净住宅 95；移动网络 75；疑似机房段 45；
    /// 机房 10；代理 5；代理 + 机房 3
    var purityProbability: Int {
        if isProxy { return isHosting ? 3 : 5 }
        if isHosting { return 10 }
        if Self.looksLikeDatacenter(org: org, isp: isp, asn: asn) { return 45 }
        if isMobile { return 75 }
        return 95
    }

    /// 疑似机房段：运营商 / 机构名 / ASN 里出现云厂商、机房关键词
    static func looksLikeDatacenter(org: String, isp: String, asn: String) -> Bool {
        let text = "\(org) \(isp) \(asn)".lowercased()
        let keywords = [
            "amazon", "google", "microsoft", "azure", "alibaba", "aliyun",
            "tencent", "cloud", "digitalocean", "linode", "vultr", "ovh",
            "hetzner", "choopa", "datacenter", "data center", "hosting",
            "server", "oracle", "akamai", "cloudflare", "leaseweb",
            "upcloud", "kamatera", "contabo", "dedicated", "colocation",
        ]
        return keywords.contains { text.contains($0) }
    }

    /// 等级：只按纯度概率划分
    var level: PurityLevel { PurityLevel.level(forPurity: purityProbability) }

    /// 一句话结论
    func verdict(lang: AppLanguage) -> String {
        if isProxy { return "verdict.proxy".localized(lang) }
        if isHosting { return "verdict.hosting".localized(lang) }
        if Self.looksLikeDatacenter(org: org, isp: isp, asn: asn) { return "verdict.suspect".localized(lang) }
        if isMobile { return "verdict.mobile".localized(lang) }
        return "verdict.clean".localized(lang)
    }

    /// 适用场景：AI / 电商 / 视频 / 游戏
    func scenarios(lang: AppLanguage) -> [ScenarioResult] {
        let hosting = hostingProbability
        return [
            ScenarioResult(
                name: "scenario.ai".localized(lang),
                status: isProxy ? .no : (hosting >= 80 ? .caution : .ok),
                reason: isProxy
                    ? "reason.ai.no".localized(lang)
                    : (hosting >= 80 ? "reason.ai.caution".localized(lang) : "reason.ai.ok".localized(lang))
            ),
            ScenarioResult(
                name: "scenario.ecommerce".localized(lang),
                status: isProxy ? .no : (isHosting ? .no : (isMobile ? .caution : .ok)),
                reason: isProxy
                    ? "reason.shop.no.proxy".localized(lang)
                    : (isHosting
                        ? "reason.shop.no.hosting".localized(lang)
                        : (isMobile ? "reason.shop.caution".localized(lang) : "reason.shop.ok".localized(lang)))
            ),
            ScenarioResult(
                name: "scenario.video".localized(lang),
                status: isProxy ? .caution : (isHosting ? .caution : .ok),
                reason: isProxy
                    ? "reason.video.caution.proxy".localized(lang)
                    : (isHosting ? "reason.video.caution.hosting".localized(lang) : "reason.video.ok".localized(lang))
            ),
            ScenarioResult(
                name: "scenario.game".localized(lang),
                status: (isProxy || isHosting) ? .caution : .ok,
                reason: (isProxy || isHosting)
                    ? "reason.game.caution".localized(lang)
                    : "reason.game.ok".localized(lang)
            ),
        ]
    }

    /// 位置：国家名按当前语言本地化（JP -> 日本 / Japan），城市、地区保持原样
    func locationText(lang: AppLanguage) -> String {
        let countryName = lang.locale.localizedString(forRegionCode: countryCode) ?? country
        return [countryName, region, city].filter { !$0.isEmpty && $0 != "-" }.joined(separator: " · ")
    }

    func ipTypeText(lang: AppLanguage) -> String {
        if isHosting { return "iptype.hosting".localized(lang) }
        if Self.looksLikeDatacenter(org: org, isp: isp, asn: asn) { return "iptype.suspect".localized(lang) }
        if isMobile { return "iptype.mobile".localized(lang) }
        if isProxy { return "iptype.proxy".localized(lang) }
        return "iptype.home".localized(lang)
    }

    /// 机房 IP 那格：明确机房 → 是；疑似机房段 → 疑似；否则 → 否，与类型保持一致
    func hostingText(lang: AppLanguage) -> String {
        if isHosting { return "bool.yes".localized(lang) }
        if Self.looksLikeDatacenter(org: org, isp: isp, asn: asn) { return "bool.suspect".localized(lang) }
        return "bool.no".localized(lang)
    }

    // MARK: - 旧版遗留（不再展示，只保留以免历史版本编译断链）
    /// 旧评分：100 分起扣
    var score: Int {
        var s = 100
        if isProxy { s -= 50 }
        if isHosting { s -= 40 }
        if isMobile { s -= 10 }
        return max(0, s)
    }

    /// 旧扣分明细
    var deductions: [(title: String, points: Int)] {
        var items: [(title: String, points: Int)] = []
        if isProxy { items.append(("检测到代理 / VPN / Tor 出口", 50)) }
        if isHosting { items.append(("机房 / 数据中心 IP", 40)) }
        if isMobile { items.append(("移动蜂窝网络", 10)) }
        return items
    }
}

/// 适用场景的一行结果
struct ScenarioResult: Identifiable {
    var id: String { name }
    let name: String
    let status: ScenarioStatus
    let reason: String
}

enum ScenarioStatus {
    case ok, caution, no

    var key: String {
        switch self {
        case .ok: return "status.ok"
        case .caution: return "status.caution"
        case .no: return "status.no"
        }
    }

    func displayName(_ lang: AppLanguage) -> String { key.localized(lang) }

    var color: Color {
        switch self {
        case .ok: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .caution: return Color(red: 1.00, green: 0.75, blue: 0.25)
        case .no: return Color(red: 1.00, green: 0.30, blue: 0.35)
        }
    }
}

enum PurityLevel: String, CaseIterable {
    case pure = "纯净"
    case good = "良好"
    case fair = "一般"
    case poor = "较差"
    case polluted = "污染"

    var key: String {
        switch self {
        case .pure: return "level.pure"
        case .good: return "level.good"
        case .fair: return "level.fair"
        case .poor: return "level.poor"
        case .polluted: return "level.polluted"
        }
    }

    func displayName(_ lang: AppLanguage) -> String { key.localized(lang) }

    var adviceKey: String {
        switch self {
        case .pure: return "advice.pure"
        case .good: return "advice.good"
        case .fair: return "advice.fair"
        case .poor: return "advice.poor"
        case .polluted: return "advice.polluted"
        }
    }

    func advice(_ lang: AppLanguage) -> String { adviceKey.localized(lang) }

    /// 只按纯度概率划分：95 纯净 / 75 良好 / 45 一般 / 10 较差 / 5 及以下污染
    static func level(forPurity purity: Int) -> PurityLevel {
        switch purity {
        case 85...100: return .pure
        case 60..<85: return .good
        case 30..<60: return .fair
        case 8..<30: return .poor
        default: return .polluted
        }
    }

    /// 旧版入口（按 0-100 分划分），保留兼容
    static func level(for score: Int) -> PurityLevel {
        switch score {
        case 90...100: return .pure
        case 70..<90: return .good
        case 50..<70: return .fair
        case 30..<50: return .poor
        default: return .polluted
        }
    }

    var color: Color {
        switch self {
        case .pure: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .good: return Color(red: 0.30, green: 0.80, blue: 0.85)
        case .fair: return Color(red: 1.00, green: 0.75, blue: 0.25)
        case .poor: return Color(red: 1.00, green: 0.55, blue: 0.20)
        case .polluted: return Color(red: 1.00, green: 0.30, blue: 0.35)
        }
    }
}
