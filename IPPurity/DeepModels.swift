import Foundation

// MARK: - 连通性：地区分组
enum ProbeRegion: String, CaseIterable, Identifiable {
    case china
    case japan
    case usa
    case global

    var id: String { rawValue }

    var key: String {
        switch self {
        case .china: return "region.china"
        case .japan: return "region.japan"
        case .usa: return "region.usa"
        case .global: return "region.global"
        }
    }

    func displayName(_ lang: AppLanguage) -> String { key.localized(lang) }

    /// 旗标（SF Symbol 没有国旗，用文字旗标是系统自带 emoji 渲染，不是图片资源）
    var flag: String {
        switch self {
        case .china: return "🇨🇳"
        case .japan: return "🇯🇵"
        case .usa: return "🇺🇸"
        case .global: return "🌍"
        }
    }
}

/// 一个待测平台（我自己的选站：各平台公开可达的官方首页）
struct PlatformProbe: Identifiable {
    let id: String          // 域名
    let name: String        // 显示名
    let url: URL
    let region: ProbeRegion
    var rounds: [Int?]      // 3 轮延迟（毫秒）；nil = 该轮还没跑，-1 = 该轮超时
    var status: ProbeStatus = .pending
    var probingRound: Int? = nil  // 当前正在跑的轮次（实时点亮用）；nil = 没在跑
    var prefersGET = false        // 该站 HEAD 不可用，改用 GET 测（测通一次就记住）
    /// 最近一次跑完的状态（实时循环中分组统计以它为准，正在重测时数字不闪变）
    var lastStatus: ProbeStatus = .pending

    /// 多轮中位数（取已测出且未超时的轮次）
    var medianMs: Int? {
        let done = rounds.compactMap { $0 }.filter { $0 >= 0 }.sorted()
        guard !done.isEmpty else { return nil }
        return done[done.count / 2]
    }

    /// 是否已有跑完的结果（分组统计用，不受正在重测影响）
    var isDone: Bool { lastStatus.isDone }

    var isReachable: Bool { lastStatus.responded }
}

/// 连通性选站表（我自己的分组与选站，端点均为各站公开首页）
enum PlatformCatalog {
    static let roundsPerPlatform = 3

    static let all: [PlatformProbe] = [
        // 中国
        PlatformProbe(id: "baidu.com", name: "百度", url: URL(string: "https://www.baidu.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "bilibili.com", name: "哔哩哔哩", url: URL(string: "https://www.bilibili.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "douyin.com", name: "抖音", url: URL(string: "https://www.douyin.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "jd.com", name: "京东", url: URL(string: "https://www.jd.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "taobao.com", name: "淘宝", url: URL(string: "https://www.taobao.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "qq.com", name: "腾讯 QQ", url: URL(string: "https://www.qq.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "wechat.com", name: "微信", url: URL(string: "https://wechat.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "zhihu.com", name: "知乎", url: URL(string: "https://www.zhihu.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "weibo.com", name: "微博", url: URL(string: "https://weibo.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "mi.com", name: "小米", url: URL(string: "https://www.mi.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "deepseek.com", name: "DeepSeek", url: URL(string: "https://www.deepseek.com/")!, region: .china, rounds: [nil, nil, nil]),
        PlatformProbe(id: "xiaohongshu.com", name: "小红书", url: URL(string: "https://www.xiaohongshu.com/")!, region: .china, rounds: [nil, nil, nil]),
        // 日本
        PlatformProbe(id: "yahoo.co.jp", name: "Yahoo! JP", url: URL(string: "https://www.yahoo.co.jp/")!, region: .japan, rounds: [nil, nil, nil]),
        PlatformProbe(id: "line.me", name: "LINE", url: URL(string: "https://line.me/")!, region: .japan, rounds: [nil, nil, nil]),
        PlatformProbe(id: "rakuten.co.jp", name: "乐天", url: URL(string: "https://www.rakuten.co.jp/")!, region: .japan, rounds: [nil, nil, nil]),
        PlatformProbe(id: "nintendo.co.jp", name: "任天堂", url: URL(string: "https://www.nintendo.co.jp/")!, region: .japan, rounds: [nil, nil, nil]),
        PlatformProbe(id: "softbank.jp", name: "软银", url: URL(string: "https://www.softbank.jp/")!, region: .japan, rounds: [nil, nil, nil]),
        PlatformProbe(id: "pixiv.net", name: "Pixiv", url: URL(string: "https://www.pixiv.net/")!, region: .japan, rounds: [nil, nil, nil]),
        PlatformProbe(id: "amazon.co.jp", name: "亚马逊日本", url: URL(string: "https://www.amazon.co.jp/")!, region: .japan, rounds: [nil, nil, nil]),
        PlatformProbe(id: "google.co.jp", name: "谷歌日本", url: URL(string: "https://www.google.co.jp/")!, region: .japan, rounds: [nil, nil, nil]),
        // 美国
        PlatformProbe(id: "apple.com", name: "Apple", url: URL(string: "https://www.apple.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "google.com", name: "Google", url: URL(string: "https://www.google.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "youtube.com", name: "YouTube", url: URL(string: "https://www.youtube.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "github.com", name: "GitHub", url: URL(string: "https://github.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "chatgpt.com", name: "ChatGPT", url: URL(string: "https://chatgpt.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "claude.ai", name: "Claude", url: URL(string: "https://claude.ai/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "grok.com", name: "Grok", url: URL(string: "https://grok.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "instagram.com", name: "Instagram", url: URL(string: "https://www.instagram.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "facebook.com", name: "Facebook", url: URL(string: "https://www.facebook.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "whatsapp.com", name: "WhatsApp", url: URL(string: "https://www.whatsapp.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "discord.com", name: "Discord", url: URL(string: "https://discord.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "x.com", name: "X", url: URL(string: "https://x.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "reddit.com", name: "Reddit", url: URL(string: "https://www.reddit.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "amazon.com", name: "Amazon", url: URL(string: "https://www.amazon.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "netflix.com", name: "Netflix", url: URL(string: "https://www.netflix.com/")!, region: .usa, rounds: [nil, nil, nil]),
        PlatformProbe(id: "microsoft.com", name: "Microsoft", url: URL(string: "https://www.microsoft.com/")!, region: .usa, rounds: [nil, nil, nil]),
        // 全球
        PlatformProbe(id: "cloudflare.com", name: "Cloudflare", url: URL(string: "https://www.cloudflare.com/")!, region: .global, rounds: [nil, nil, nil]),
        PlatformProbe(id: "wikipedia.org", name: "Wikipedia", url: URL(string: "https://www.wikipedia.org/")!, region: .global, rounds: [nil, nil, nil]),
        PlatformProbe(id: "open.spotify.com", name: "Spotify", url: URL(string: "https://open.spotify.com/")!, region: .global, rounds: [nil, nil, nil]),
        PlatformProbe(id: "telegram.org", name: "Telegram", url: URL(string: "https://telegram.org/")!, region: .global, rounds: [nil, nil, nil]),
        PlatformProbe(id: "tiktok.com", name: "TikTok", url: URL(string: "https://www.tiktok.com/")!, region: .global, rounds: [nil, nil, nil]),
        PlatformProbe(id: "npmjs.com", name: "npm", url: URL(string: "https://www.npmjs.com/")!, region: .global, rounds: [nil, nil, nil]),
        PlatformProbe(id: "cdn.jsdelivr.net", name: "jsDelivr", url: URL(string: "https://cdn.jsdelivr.net/")!, region: .global, rounds: [nil, nil, nil]),
        PlatformProbe(id: "deepl.com", name: "DeepL", url: URL(string: "https://www.deepl.com/")!, region: .global, rounds: [nil, nil, nil]),
    ]

    /// 全球延迟：本机到各区域代表站点的延迟（我自己的选站）
    static let latencyTargets: [(name: String, region: String, url: URL)] = [
        ("百度", "中国", URL(string: "https://www.baidu.com/")!),
        ("谷歌日本", "日本", URL(string: "https://www.google.co.jp/")!),
        ("亚马逊日本", "日本", URL(string: "https://www.amazon.co.jp/")!),
        ("谷歌新加坡", "新加坡", URL(string: "https://www.google.com.sg/")!),
        ("Cloudflare", "全球", URL(string: "https://www.cloudflare.com/")!),
        ("GitHub", "美国", URL(string: "https://github.com/")!),
        ("谷歌美国", "美国", URL(string: "https://www.google.com/")!),
        ("亚马逊美国", "美国", URL(string: "https://www.amazon.com/")!),
        ("微软", "美国", URL(string: "https://www.microsoft.com/")!),
        ("苹果", "美国", URL(string: "https://www.apple.com/")!),
        ("亚马逊德国", "德国", URL(string: "https://www.amazon.de/")!),
        ("谷歌英国", "英国", URL(string: "https://www.google.co.uk/")!),
        ("亚马逊澳洲", "澳大利亚", URL(string: "https://www.amazon.com.au/")!),
    ]
}

/// 延迟着色（我自己的分档）
enum LatencyGrade {
    case fast    // 快
    case medium  // 一般
    case slow    // 慢

    static func grade(for ms: Int) -> LatencyGrade {
        if ms <= 150 { return .fast }
        if ms <= 350 { return .medium }
        return .slow
    }
}

// MARK: - AI 风险检测
enum AIService: String, CaseIterable, Identifiable {
    case claude
    case gpt

    var id: String { rawValue }
}

struct AIEndpointResult: Identifiable {
    var id: String { name }
    let name: String
    let url: String
    var status: ProbeStatus = .pending
    var latencyMs: Int?
    var challenged: Bool = false
}

enum AIRiskLevel {
    case low
    case medium
    case high
    case unknown // 服务不可达，无法评估

    var key: String {
        switch self {
        case .low: return "ai.risk.low"
        case .medium: return "ai.risk.medium"
        case .high: return "ai.risk.high"
        case .unknown: return "ai.risk.unknown"
        }
    }

    func displayName(_ lang: AppLanguage) -> String { key.localized(lang) }
}

struct AIRiskAssessment: Identifiable {
    var id: String { service.rawValue }
    let service: AIService
    var endpoints: [AIEndpointResult]
    /// 本机评估分（0-100）：由纯度概率推导，不是官方分数；nil = 服务不可达，无法评估
    var score: Int?
    var level: AIRiskLevel
    var adviceKey: String
}

// MARK: - 深度查询
/// 多源比对的一行：字段名 + 三个源各自的值
struct CompareRow: Identifiable {
    var id: String { field }
    let field: String
    let whoValue: String
    let apiValue: String
    let infoValue: String
    /// 三个源是否一致
    var match: Bool {
        let values = [whoValue, apiValue, infoValue].filter { $0 != "-" && !$0.isEmpty }
        guard let first = values.first else { return true }
        return values.allSatisfy { $0 == first }
    }
}

/// 三个源的原始数据（用于比对页展示）
struct SourceBreakdown {
    let who: SourceFields
    let api: SourceFields
    let info: SourceFields
}

struct SourceFields {
    let country: String
    let region: String
    let city: String
    let asn: String
    let isp: String
    let latitude: Double?
    let longitude: Double?
}

/// 端口探测结果（出站连通性）
struct PortResult: Identifiable {
    var id: String { "\(host):\(port)" }
    let host: String
    let port: Int
    let label: String
    var status: ProbeStatus = .pending
    var latencyMs: Int?
}

/// DNSBL 黑名单结果
struct DNSBLCheckResult: Identifiable {
    var id: String { zone }
    let zone: String
    let label: String
    var result: DNSBLResult = .failed
}

/// STUN 探测结果
struct STUNCheckResult: Identifiable {
    var id: String { server }
    let server: String
    var mappedIP: String?
    var latencyMs: Int?
    var status: ProbeStatus = .pending
}

/// 人机流量启发式判断（我自己的规则，界面上会写明是启发式）
enum TrafficKind {
    case human
    case machine
    case mixed

    var key: String {
        switch self {
        case .human: return "traffic.human"
        case .machine: return "traffic.machine"
        case .mixed: return "traffic.mixed"
        }
    }

    func displayName(_ lang: AppLanguage) -> String { key.localized(lang) }
}
