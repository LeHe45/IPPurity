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

    /// 纯度评分：100 分起扣
    var score: Int {
        var s = 100
        if isProxy { s -= 50 }
        if isHosting { s -= 40 }
        if isMobile { s -= 10 }
        return max(0, s)
    }

    var level: PurityLevel { PurityLevel.level(for: score) }

    /// 扣分明细（界面展示用）
    var deductions: [(title: String, points: Int)] {
        var items: [(title: String, points: Int)] = []
        if isProxy { items.append(("检测到代理 / VPN / Tor 出口", 50)) }
        if isHosting { items.append(("机房 / 数据中心 IP", 40)) }
        if isMobile { items.append(("移动蜂窝网络", 10)) }
        return items
    }

    var locationText: String {
        [country, region, city].filter { !$0.isEmpty && $0 != "-" }.joined(separator: " · ")
    }

    var ipTypeText: String {
        if isHosting { return "机房 / 数据中心" }
        if isMobile { return "移动网络" }
        if isProxy { return "代理出口" }
        return "家庭宽带 / 住宅"
    }
}

enum PurityLevel: String, CaseIterable {
    case pure = "纯净"
    case good = "良好"
    case fair = "一般"
    case poor = "较差"
    case polluted = "污染"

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

    var advice: String {
        switch self {
        case .pure: return "非常干净的住宅 IP，大多数平台都会放行。"
        case .good: return "整体干净，个别风控严格的平台可能多一道验证。"
        case .fair: return "有一定机房或代理特征，部分平台可能限流或弹验证。"
        case .poor: return "机房 / 代理特征明显，很多平台会拦截或要求验证。"
        case .polluted: return "高风险 IP，建议换回干净的住宅网络后再试。"
        }
    }
}
