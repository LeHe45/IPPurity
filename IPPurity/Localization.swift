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
    "auto.detecting": [.zh: "正在检测…", .en: "Detecting…"],
    "alert.failed": [.zh: "查询失败", .en: "Lookup failed"],
    "alert.ok": [.zh: "知道了", .en: "OK"],
    "history.title": [.zh: "检测历史", .en: "History"],
    "history.clear": [.zh: "清空", .en: "Clear"],
    "history.showAll": [.zh: "展开全部", .en: "Show all"],
    "history.showLess": [.zh: "收起", .en: "Show less"],
    "checked.at": [.zh: "检测时间：%@  ·  数据：ipwho.is + ip-api.com + ipinfo.io", .en: "Checked: %@  ·  Data: ipwho.is + ip-api.com + ipinfo.io"],
    "footer.prob.note": [.zh: "概率为估算值：依据检测信号综合判断，仅供参考", .en: "Probabilities are estimates based on detection signals, for reference only"],
    "footer.orig": [.zh: "乐何二次开发 · 仅供学习，禁止商业用途", .en: "Secondary development by LeHe · For learning only, no commercial use"],
    "footer.law": [.zh: "须符合中国大陆内地相应的法律法规，禁止从事违法行为", .en: "Use must comply with applicable laws in mainland China; illegal use is prohibited"],
    "footer.version": [.zh: "IPPurity · v2.0", .en: "IPPurity · v2.0"],

    // MARK: 底部 Tab
    "tab.home": [.zh: "检测", .en: "Check"],
    "tab.connect": [.zh: "连通", .en: "Connect"],
    "tab.ai": [.zh: "AI 风险", .en: "AI Risk"],
    "tab.deep": [.zh: "深度", .en: "Deep"],

    // MARK: 首页新版（参考图样式）
    "app.tagline": [.zh: "检测您的IP纯度，了解真实网络环境", .en: "Check your IP purity and see your real network"],
    "purity.title": [.zh: "纯度概览", .en: "Purity overview"],
    "ipinfo.title": [.zh: "IP 信息", .en: "IP info"],
    "risk.title": [.zh: "风险检测", .en: "Risk check"],
    "risk.network": [.zh: "网络风险", .en: "Network risk"],
    "risk.safe": [.zh: "安全", .en: "Safe"],
    "risk.general": [.zh: "一般", .en: "Moderate"],
    "risk.risky": [.zh: "有风险", .en: "At risk"],
    "risk.iptype": [.zh: "当前 IP 属性", .en: "Current IP attributes"],

    // MARK: 主题设置（默认 = 参考图那套深色毛玻璃样式）
    "theme.title": [.zh: "主题设置", .en: "Theme"],
    "theme.dark": [.zh: "深色", .en: "Dark"],
    "theme.darkNote": [.zh: "默认 · 参考图样式", .en: "Default · Reference style"],
    "theme.light": [.zh: "浅色", .en: "Light"],
    "theme.system": [.zh: "跟随系统", .en: "System"],
    "theme.done": [.zh: "完成", .en: "Done"],

    // MARK: 地区
    "region.china": [.zh: "中国", .en: "China"],
    "region.japan": [.zh: "日本", .en: "Japan"],
    "region.usa": [.zh: "美国", .en: "USA"],
    "region.global": [.zh: "全球", .en: "Global"],

    // MARK: 连通性
    "connect.title": [.zh: "网络连通性", .en: "Connectivity"],
    "connect.subtitle": [.zh: "本机直接向各站发起轻量请求，测往返延迟", .en: "Lightweight requests from this device measure round-trip latency"],
    "connect.retest": [.zh: "重新测试", .en: "Retest"],
    "connect.reachable": [.zh: "平台可达", .en: "reachable"],
    "connect.live": [.zh: "实时检测中 · 第 {n} 轮", .en: "Live · Round {n}"],
    "connect.failed": [.zh: "失败", .en: "Failed"],
    "connect.done": [.zh: "测试完成", .en: "Done"],
    "connect.groupStats": [.zh: "可达 {x}/{y} · 平均 {z}ms", .en: "{x}/{y} reachable · avg {z}ms"],
    "connect.refresh": [.zh: "刷新", .en: "Refresh"],
    "connect.timeout": [.zh: "超时", .en: "Timeout"],
    "connect.restricted": [.zh: "受限", .en: "Restricted"],
    "connect.restrictedShort": [.zh: "受限", .en: "Limited"],
    "connect.note": [.zh: "每站 3 轮取中位数，测完自动循环实时更新；“受限”是服务器回了但拒绝或拦截，“超时”是没有回音，“失败”是请求本身出错。HEAD 被拒的站会自动改用 GET 再测一次。", .en: "3 rounds per site, median shown; loops automatically for live updates. “Restricted” means the server refused; “Timeout” means no answer; “Failed” means the request itself errored. Sites that reject HEAD are retried with GET."],
    "latency.title": [.zh: "全球延迟", .en: "Global latency"],
    "latency.subtitle": [.zh: "HTTP 请求耗时（含 DNS 与建连），每站 3 轮取最快，自动循环更新", .en: "HTTP request time (incl. DNS + connect), fastest of 3 rounds per site, auto-refreshing"],

    // MARK: AI 风险
    "ai.title": [.zh: "AI 风险检测", .en: "AI Risk Check"],
    "ai.subtitle": [.zh: "实测 AI 服务端点，再结合本机 IP 信号评估", .en: "Live AI endpoint checks combined with this IP's signals"],
    "ai.testing": [.zh: "正在检测 AI 服务…", .en: "Checking AI services…"],
    "ai.ipAttributes": [.zh: "当前 IP 属性", .en: "Current IP attributes"],
    "ai.claude": [.zh: "Claude 检测", .en: "Claude Check"],
    "ai.gpt": [.zh: "ChatGPT · Codex 检测", .en: "ChatGPT · Codex Check"],
    "ai.localScore": [.zh: "本机评估分", .en: "Local score"],
    "ai.risk.low": [.zh: "低风险", .en: "Low risk"],
    "ai.risk.medium": [.zh: "中风险", .en: "Medium risk"],
    "ai.risk.high": [.zh: "高风险", .en: "High risk"],
    "ai.risk.unknown": [.zh: "无法评估", .en: "Can't assess"],
    "ai.advice.low": [.zh: "IP 干净，服务端点通畅，正常使用。", .en: "Clean IP and reachable endpoints, good to use."],
    "ai.advice.medium": [.zh: "有一定风险特征，个别操作可能触发验证。", .en: "Some risk traits, occasional verification is possible."],
    "ai.advice.high": [.zh: "风险特征明显，服务可能拦截或要求验证，建议换干净 IP。", .en: "Clear risk traits, the service may block or challenge. Use a cleaner IP."],
    "ai.advice.blocked": [.zh: "服务端点返回了人机验证拦截，当前 IP 访问该服务受限。", .en: "An endpoint returned a human-verification challenge, this IP is restricted there."],
    "ai.advice.unknown": [.zh: "服务端点不可达，无法评估，请检查网络后重试。", .en: "Endpoints unreachable, can't assess. Check the network and retry."],
    "ai.challenged": [.zh: "人机验证", .en: "Challenge"],
    "ai.note": [.zh: "分数是本机评估分，由纯度概率推导，不是 Claude / OpenAI 的官方分数；端点状态是实测结果。", .en: "The score is a local assessment derived from the purity probability, not an official Claude / OpenAI score. Endpoint states are measured live."],

    // MARK: 深度查询
    "deep.title": [.zh: "IP 深度查询", .en: "Deep IP Lookup"],
    "deep.subtitle": [.zh: "多源比对、端口、黑名单、DNS 与 UDP 出口", .en: "Multi-source compare, ports, blocklists, DNS and UDP egress"],
    "deep.empty": [.zh: "暂无数据，先点右上角重新测试", .en: "No data yet, tap Retest at the top right"],
    "deep.testing": [.zh: "检测中…", .en: "Checking…"],
    "deep.failed": [.zh: "查询失败", .en: "Failed"],
    "deep.unsupported": [.zh: "暂不支持", .en: "Not supported yet"],
    "deep.vpn": [.zh: "VPN", .en: "VPN"],
    "deep.vpnOn": [.zh: "已开启", .en: "On"],
    "deep.vpnOff": [.zh: "未开启", .en: "Off"],
    "deep.proxy": [.zh: "代理", .en: "Proxy"],
    "deep.proxyOn": [.zh: "已配置", .en: "Set"],
    "deep.proxyOff": [.zh: "未配置", .en: "Not set"],
    "deep.compare.title": [.zh: "多源比对", .en: "Multi-source compare"],
    "deep.compare.note": [.zh: "三个源口径不一致时，结论仍以首页的统一判断为准。", .en: "When sources disagree, the verdict on the home tab still applies."],
    "deep.source.who": [.zh: "ipwho.is", .en: "ipwho.is"],
    "deep.source.api": [.zh: "ip-api.com", .en: "ip-api.com"],
    "deep.source.info": [.zh: "ipinfo.io", .en: "ipinfo.io"],
    "deep.field.country": [.zh: "国家", .en: "Country"],
    "deep.field.region": [.zh: "地区", .en: "Region"],
    "deep.field.city": [.zh: "城市", .en: "City"],
    "deep.field.asn": [.zh: "ASN", .en: "ASN"],
    "deep.field.isp": [.zh: "运营商", .en: "ISP"],
    "deep.field.coords": [.zh: "经纬度", .en: "Coords"],
    "deep.traffic.title": [.zh: "人机流量", .en: "Human / bot traffic"],
    "traffic.human": [.zh: "人类流量特征", .en: "Human-like traffic"],
    "traffic.machine": [.zh: "机器流量特征", .en: "Machine-like traffic"],
    "traffic.mixed": [.zh: "混合流量特征", .en: "Mixed traffic"],
    "deep.traffic.rule": [.zh: "启发式判断：机房/代理出口常被用于自动化流量，住宅出口更像真人使用，仅供参考。", .en: "Heuristic: datacenter / proxy exits are often used for automated traffic, residential exits look human. For reference only."],
    "deep.ports.title": [.zh: "端口探测", .en: "Port probe"],
    "deep.ports.subtitle": [.zh: "出站连通性", .en: "Outbound reachability"],
    "deep.port.closed": [.zh: "不通", .en: "Closed"],
    "deep.dnsbl.title": [.zh: "滥用与黑名单", .en: "Abuse & blocklists"],
    "deep.dnsbl.clean": [.zh: "未收录", .en: "Not listed"],
    "deep.dnsbl.listed": [.zh: "已收录", .en: "Listed"],
    "deep.dnsbl.note": [.zh: "通过公开 DNSBL 查询；查不到不代表绝对干净，收录基本可以确认有滥用记录。", .en: "Checked against public DNSBLs. Not listed doesn't guarantee clean; listed means abuse records exist."],
    "deep.dns.title": [.zh: "DNS 泄露检测", .en: "DNS leak check"],
    "deep.dns.resolver": [.zh: "DNS 解析器", .en: "DNS resolver"],
    "deep.dns.resolverGeo": [.zh: "解析器归属", .en: "Resolver location"],
    "deep.dns.consistent": [.zh: "系统与 DoH 解析一致", .en: "System vs DoH match"],
    "deep.dns.verdict": [.zh: "结论", .en: "Verdict"],
    "deep.dns.ok": [.zh: "未见泄露", .en: "No leak seen"],
    "deep.dns.leak": [.zh: "可能泄露或分流", .en: "Possible leak or split"],
    "deep.stun.title": [.zh: "WebRTC UDP 出口（STUN）", .en: "WebRTC UDP egress (STUN)"],
    "deep.stun.verdict": [.zh: "结论", .en: "Verdict"],
    "deep.stun.ok": [.zh: "UDP 与 TCP 出口一致", .en: "UDP matches TCP egress"],
    "deep.stun.leak": [.zh: "UDP 走了不同出口", .en: "UDP uses a different exit"],
    "deep.stun.unreachable": [.zh: "UDP 不通，无法判断", .en: "UDP blocked, can't tell"],
    "deep.stun.note": [.zh: "App 本身不用 WebRTC，这里测的是浏览器 WebRTC 会走的 UDP 路径；UDP 不通时显示无法判断，不是“安全”。", .en: "The app itself doesn't use WebRTC; this tests the UDP path browsers would use. UDP blocked means can't tell, not safe."],
    "deep.cf.title": [.zh: "Cloudflare 检测", .en: "Cloudflare check"],
    "deep.cf.ip": [.zh: "CF 看到的出口 IP", .en: "Egress IP seen by CF"],
    "deep.cf.colo": [.zh: "命中节点", .en: "Edge node"],
    "deep.cf.loc": [.zh: "节点地区", .en: "Node region"],
    "deep.cf.warp": [.zh: "WARP", .en: "WARP"],
    "deep.cf.warpOff": [.zh: "未开启", .en: "Off"],
    "deep.cf.warpOn": [.zh: "已开启", .en: "On"],
    "deep.cf.proto": [.zh: "协议", .en: "Protocol"],
    "deep.cf.latency": [.zh: "延迟", .en: "Latency"],
    "deep.cf.split": [.zh: "CF 看到的出口 IP 与本机出口不一致，说明 Cloudflare 流量走了分流。", .en: "The egress IP seen by Cloudflare differs from this IP, so Cloudflare traffic is split."],
    "deep.rdap.title": [.zh: "注册信息（RDAP）", .en: "Registration (RDAP)"],
    "deep.rdap.cidr": [.zh: "网段", .en: "CIDR"],
    "deep.rdap.org": [.zh: "注册机构", .en: "Organization"],
    "deep.rdap.country": [.zh: "注册国家", .en: "Country"],
    "deep.rdap.abuse": [.zh: "滥用联系", .en: "Abuse contact"],
    "deep.note": [.zh: "本页全部是本机实测或公开免费接口返回的数据；做不出的项显示“暂不支持”，不编造结果。", .en: "Everything here is measured on-device or from public free sources. Unsupported items show as such, never made up."],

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
    "verdict.clean": [.zh: "干净的住宅 IP，适用面广。", .en: "A clean residential IP, broadly usable."],

    // MARK: IP 类型
    "iptype.hosting": [.zh: "机房 / 数据中心", .en: "Datacenter"],
    "iptype.mobile": [.zh: "移动网络", .en: "Mobile network"],
    "iptype.proxy": [.zh: "代理出口", .en: "Proxy exit"],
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
