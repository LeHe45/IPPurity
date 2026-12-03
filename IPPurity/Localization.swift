import SwiftUI

// MARK: - 应用内语言：中文 / English
// 用 Swift 字典做本地化（不依赖 .lproj 资源文件，
// 这样通过 GitHub API 推送文件时不需要改工程配置也不会丢翻译）。
// 界面字体全部用系统字体，iOS 会按语言自动选用合适的字形
// （中文用苹方、英文用 San Francisco，日韩等文字同样自动适配）。

enum AppLanguage: String, CaseIterable {
    case zh = "zh"
    case en = "en"

    /// 当前存在 UserDefaults 里的语言（没存过默认中文）
    static var current: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: "IPPurity.language") ?? "zh"
        return AppLanguage(rawValue: raw) ?? .zh
    }

    /// 切换按钮上显示的目标语言
    var toggleLabel: String { self == .zh ? "EN" : "中文" }

    /// 按当前语言取国家/地区名（zh -> 日本，en -> Japan）
    var locale: Locale { Locale(identifier: self == .zh ? "zh_CN" : "en_US") }
}

final class LanguageManager: ObservableObject {
    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "IPPurity.language") }
    }

    init() { self.language = AppLanguage.current }

    func toggle() { language = (language == .zh ? .en : .zh) }
}

private let strings: [String: [AppLanguage: String]] = [
    // MARK: 界面
    "app.title": [.zh: "IP纯度查询", .en: "IP Purity Check"],
    "app.subtitle": [.zh: "IP PURITY CHECK", .en: "IP PURITY CHECK"],
    "search.placeholder": [.zh: "输入 IP 地址，例如 8.8.8.8", .en: "Enter an IP, e.g. 8.8.8.8"],
    "button.check": [.zh: "检测该 IP", .en: "Check this IP"],
    "button.myip": [.zh: "本机 IP", .en: "My IP"],
    "current.ip": [.zh: "当前 IP", .en: "Current IP"],
    "copy": [.zh: "复制", .en: "Copy"],
    "copied": [.zh: "已复制", .en: "Copied"],
    "loading": [.zh: "正在查询 IP 信息…", .en: "Looking up IP info…"],
    "empty": [.zh: "点「本机 IP」开始检测，或输入任意 IP 查询", .en: "Tap “My IP” to start, or enter any IP to check"],
    "alert.failed": [.zh: "查询失败", .en: "Lookup failed"],
    "alert.ok": [.zh: "知道了", .en: "OK"],
    "history.title": [.zh: "检测历史", .en: "History"],
    "history.clear": [.zh: "清空", .en: "Clear"],
    "history.showAll": [.zh: "展开全部", .en: "Show all"],
    "history.showLess": [.zh: "收起", .en: "Show less"],
    "checked.at": [.zh: "检测时间：%@  ·  数据：ipwho.is + ip-api.com", .en: "Checked: %@  ·  Data: ipwho.is + ip-api.com"],
    "footer.prob.note": [.zh: "概率为估算值：依据检测信号综合判断，仅供参考", .en: "Probabilities are estimates based on detection signals, for reference only"],
    "footer.orig": [.zh: "乐何二次开发 · 仅供学习，禁止商业用途", .en: "Secondary development by LeHe · For learning only, no commercial use"],
    "footer.law": [.zh: "须符合中国大陆内地相应的法律法规，禁止从事违法行为", .en: "Use must comply with applicable laws in mainland China; illegal use is prohibited"],
    "footer.version": [.zh: "IPPurity · v1.1", .en: "IPPurity · v1.1"],

    // MARK: 概率
    "prob.purity": [.zh: "纯度概率", .en: "Purity probability"],
    "prob.hosting": [.zh: "机房概率", .en: "Datacenter probability"],
    "prob.proxy": [.zh: "代理概率", .en: "Proxy probability"],
    "verdict.title": [.zh: "结论", .en: "Verdict"],

    // MARK: 等级
    "level.pure": [.zh: "纯净", .en: "Pure"],
    "level.good": [.zh: "良好", .en: "Good"],
    "level.fair": [.zh: "一般", .en: "Fair"],
    "level.poor": [.zh: "较差", .en: "Poor"],
    "level.polluted": [.zh: "污染", .en: "Polluted"],
    "advice.pure": [.zh: "非常干净的住宅 IP，大多数平台都会放行。", .en: "A very clean residential IP, most platforms allow it."],
    "advice.good": [.zh: "整体干净，个别风控严格的平台可能多一道验证。", .en: "Mostly clean, strict platforms may ask for one extra check."],
    "advice.fair": [.zh: "有一定机房或代理特征，部分平台可能限流或弹验证。", .en: "Some datacenter or proxy traits, some platforms may throttle or challenge."],
    "advice.poor": [.zh: "机房 / 代理特征明显，很多平台会拦截或要求验证。", .en: "Clear datacenter / proxy traits, many platforms will block or challenge."],
    "advice.polluted": [.zh: "高风险 IP，建议换回干净的住宅网络后再试。", .en: "High-risk IP, switch back to a clean residential network and try again."],

    // MARK: 结论
    "verdict.proxy": [.zh: "检测到代理出口，多数平台会重点审查。", .en: "Proxy exit detected, most platforms will scrutinize it."],
    "verdict.hosting": [.zh: "机房 IP，适合跑服务，不适合需要真人环境的场景。", .en: "Datacenter IP, good for servers, not for scenarios needing a real-user environment."],
    "verdict.mobile": [.zh: "移动网络 IP，纯度中等，日常使用没问题。", .en: "Mobile network IP, medium purity, fine for everyday use."],
    "verdict.suspect": [.zh: "疑似机房段 IP，纯度一般。", .en: "Looks like a datacenter range, average purity."],
    "verdict.clean": [.zh: "干净的住宅 IP，适用面广。", .en: "A clean residential IP, broadly usable."],

    // MARK: IP 类型
    "iptype.hosting": [.zh: "机房 / 数据中心", .en: "Datacenter"],
    "iptype.mobile": [.zh: "移动网络", .en: "Mobile network"],
    "iptype.proxy": [.zh: "代理出口", .en: "Proxy exit"],
    "iptype.suspect": [.zh: "疑似机房", .en: "Suspected datacenter"],
    "iptype.home": [.zh: "家庭宽带 / 住宅", .en: "Home broadband"],

    // MARK: 适用场景
    "scenarios.title": [.zh: "适用场景", .en: "Best for"],
    "scenario.ai": [.zh: "AI 工具", .en: "AI tools"],
    "scenario.ecommerce": [.zh: "电商平台", .en: "E-commerce"],
    "scenario.video": [.zh: "视频流媒体", .en: "Video streaming"],
    "scenario.game": [.zh: "游戏娱乐", .en: "Gaming"],
    "status.ok": [.zh: "可用", .en: "Good to use"],
    "status.caution": [.zh: "慎用", .en: "Use with caution"],
    "status.no": [.zh: "不建议", .en: "Not recommended"],
    "reason.ai.ok": [.zh: "干净 IP，AI 服务通常直接放行", .en: "Clean IP, AI services usually allow it"],
    "reason.ai.caution": [.zh: "机房 IP 可能触发 AI 服务的人机验证", .en: "Datacenter IPs may trigger extra verification on AI services"],
    "reason.ai.no": [.zh: "代理出口常被 AI 服务拦截", .en: "Proxy exits are often blocked by AI services"],
    "reason.shop.ok": [.zh: "干净 IP，风控通过率高", .en: "Clean IP, passes risk checks easily"],
    "reason.shop.caution": [.zh: "移动 IP 偶发验证", .en: "Mobile IPs may occasionally trigger verification"],
    "reason.shop.no.hosting": [.zh: "电商风控严格，机房 IP 容易封号", .en: "Strict risk controls; datacenter IPs risk bans"],
    "reason.shop.no.proxy": [.zh: "代理 IP 容易触发电商风控", .en: "Proxy IPs often trigger risk controls"],
    "reason.video.ok": [.zh: "网络干净，播放稳定", .en: "Clean connection, stable playback"],
    "reason.video.caution.proxy": [.zh: "代理可能影响地区解锁", .en: "Proxy may affect region unlocking"],
    "reason.video.caution.hosting": [.zh: "机房 IP 部分流媒体会限速或屏蔽", .en: "Some streaming services throttle or block datacenter IPs"],
    "reason.game.ok": [.zh: "延迟与风控影响小", .en: "Low impact on latency and risk checks"],
    "reason.game.caution": [.zh: "机房或代理可能影响延迟与账号安全", .en: "Datacenter or proxy may affect latency and account safety"],

    // MARK: 详情
    "tile.location": [.zh: "位置", .en: "Location"],
    "tile.isp": [.zh: "运营商", .en: "ISP"],
    "tile.asn": [.zh: "ASN", .en: "ASN"],
    "tile.iptype": [.zh: "IP 类型", .en: "IP type"],
    "tile.proxy": [.zh: "代理 / VPN", .en: "Proxy / VPN"],
    "tile.hosting": [.zh: "机房 IP", .en: "Hosting IP"],
    "tile.timezone": [.zh: "时区", .en: "Time zone"],
    "tile.coords": [.zh: "经纬度", .en: "Coordinates"],
    "bool.yes": [.zh: "是", .en: "Yes"],
    "bool.no": [.zh: "否", .en: "No"],
    "bool.suspect": [.zh: "疑似", .en: "Suspected"],

    // MARK: 报错
    "err.invalid": [.zh: "IP 地址格式不正确", .en: "Invalid IP address format"],
    "err.network": [.zh: "网络请求失败：%@", .en: "Network request failed: %@"],
    "err.nodata": [.zh: "查询服务没有返回数据", .en: "Lookup service returned no data"],
]

extension String {
    /// 取当前 key 在指定语言下的文案，缺失时回落中文，再缺失返回 key 本身
    func localized(_ lang: AppLanguage) -> String {
        strings[self]?[lang] ?? strings[self]?[.zh] ?? self
    }
}
