import SwiftUI

/// 深度查询页：多源比对、端口、黑名单、DNS 泄露、STUN、Cloudflare、RDAP、人机流量
struct DeepQueryView: View {
    @ObservedObject var checker: DeepQueryChecker
    @ObservedObject var ipChecker: IPChecker
    var lang: AppLanguage
    @Environment(\.themePalette) private var palette

    private var report: IPReport? { ipChecker.report }
    private var breakdown: SourceBreakdown? { ipChecker.sourceBreakdown }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerCard
                compareCard
                trafficCard
                portsCard
                dnsblCard
                dnsLeakCard
                stunCard
                cloudflareCard
                rdapCard
                noteCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .task(id: ipChecker.report?.ip) {
            if let report = ipChecker.report {
                await checker.runAll(report: report, breakdown: ipChecker.sourceBreakdown)
            }
        }
    }

    // MARK: - 顶部
    private var headerCard: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("deep.title".localized(lang))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(palette.text)
                    Text("deep.subtitle".localized(lang))
                        .font(.system(size: 12))
                        .foregroundColor(palette.textMuted)
                }
                Spacer()
                Button {
                    Task { await checker.runAll(report: report, breakdown: breakdown) }
                } label: {
                    Label("connect.retest".localized(lang), systemImage: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.surfaceStrong)
                        .clipShape(Capsule())
                }
                .disabled(checker.isRunning)
                .opacity(checker.isRunning ? 0.5 : 1)
            }
            HStack(spacing: 10) {
                StatusPill(
                    label: "deep.vpn".localized(lang),
                    on: checker.vpnActive,
                    onText: "deep.vpnOn".localized(lang),
                    offText: "deep.vpnOff".localized(lang)
                )
                StatusPill(
                    label: "deep.proxy".localized(lang),
                    on: checker.proxyOn,
                    onText: "deep.proxyOn".localized(lang),
                    offText: "deep.proxyOff".localized(lang)
                )
                Spacer()
                if checker.isRunning {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: palette.text))
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 多源比对
    private var compareCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("deep.compare.title".localized(lang))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            if checker.comparison.isEmpty {
                Text("deep.empty".localized(lang))
                    .font(.subheadline)
                    .foregroundColor(palette.textMuted)
            } else {
                // 表头
                HStack {
                    Text("")
                        .frame(width: 52, alignment: .leading)
                    Text("deep.source.who".localized(lang))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("deep.source.api".localized(lang))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("deep.source.info".localized(lang))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(palette.textTertiary)
                ForEach(checker.comparison) { row in
                    HStack(alignment: .top) {
                        Text(row.field.localized(lang))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(palette.textSecondary)
                            .frame(width: 52, alignment: .leading)
                        CompareValue(text: row.whoValue, match: row.match)
                        CompareValue(text: row.apiValue, match: row.match)
                        CompareValue(text: row.infoValue, match: row.match)
                    }
                    .padding(.vertical, 3)
                    if row.id != checker.comparison.last?.id {
                        Divider().background(palette.divider)
                    }
                }
                Text("deep.compare.note".localized(lang))
                    .font(.caption)
                    .foregroundColor(palette.textTertiary)
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 人机流量
    private var trafficCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("deep.traffic.title".localized(lang))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            if let traffic = checker.traffic {
                HStack(spacing: 10) {
                    Image(systemName: traffic == .human ? "person.fill" : (traffic == .machine ? "cpu.fill" : "person.2.fill"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(palette.text)
                        .frame(width: 32, height: 32)
                        .background(palette.surfaceStrong)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(traffic.displayName(lang))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(palette.text)
                        Text("deep.traffic.rule".localized(lang))
                            .font(.system(size: 12))
                            .foregroundColor(palette.textMuted)
                    }
                }
            } else {
                Text("deep.empty".localized(lang))
                    .font(.subheadline)
                    .foregroundColor(palette.textMuted)
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 端口
    private var portsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("deep.ports.title".localized(lang))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(palette.text)
                Spacer()
                Text("deep.ports.subtitle".localized(lang))
                    .font(.caption)
                    .foregroundColor(palette.textMuted)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(checker.ports) { port in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(portDotColor(port.status))
                            .frame(width: 7, height: 7)
                        Text(port.label)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(palette.text)
                        Text("\(port.port)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(palette.textMuted)
                        Spacer()
                        if port.status == .testing {
                            PulsingDot(color: Color(red: 0.30, green: 0.80, blue: 0.85))
                        } else if let ms = port.latencyMs {
                            Text("\(ms)ms")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundColor(Color(red: 0.20, green: 0.85, blue: 0.55))
                                .contentTransition(.numericText())
                        } else if port.status.isDone {
                            Text("deep.port.closed".localized(lang))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(palette.textTertiary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(palette.surfaceSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 黑名单
    private var dnsblCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("deep.dnsbl.title".localized(lang))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            ForEach(checker.dnsbl) { item in
                HStack(spacing: 10) {
                    Text(item.label)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(palette.text)
                    Spacer()
                    switch item.result {
                    case .clean:
                        Text("deep.dnsbl.clean".localized(lang))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(red: 0.20, green: 0.85, blue: 0.55))
                    case .listed:
                        Text("deep.dnsbl.listed".localized(lang))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(red: 1.00, green: 0.30, blue: 0.35))
                    case .failed:
                        Text("deep.failed".localized(lang))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(palette.textTertiary)
                    }
                }
                .padding(.vertical, 3)
                if item.id != checker.dnsbl.last?.id {
                    Divider().background(palette.divider)
                }
            }
            Text("deep.dnsbl.note".localized(lang))
                .font(.caption)
                .foregroundColor(palette.textTertiary)
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - DNS 泄露
    private var dnsLeakCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("deep.dns.title".localized(lang))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            if !checker.dnsChecked {
                HStack {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: palette.text))
                    Text("deep.testing".localized(lang))
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }
            } else {
                KVRow(label: "deep.dns.resolver".localized(lang), value: checker.resolverIP ?? "-")
                KVRow(label: "deep.dns.resolverGeo".localized(lang), value: checker.resolverGeo ?? "-")
                KVRow(label: "deep.dns.consistent".localized(lang),
                      value: checker.dnsConsistent.map { $0 ? "bool.yes".localized(lang) : "bool.no".localized(lang) } ?? "-")
                let verdict = checker.dnsLeakVerdict(egressCountry: report?.country)
                HStack(spacing: 10) {
                    Text("deep.dns.verdict".localized(lang))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(palette.textSecondary)
                    Spacer()
                    Text(dnsVerdictText(verdict))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(dnsVerdictColor(verdict))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(dnsVerdictColor(verdict).opacity(0.14))
                        .clipShape(Capsule())
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - STUN / WebRTC
    private var stunCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("deep.stun.title".localized(lang))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            ForEach(checker.stunResults) { item in
                HStack(spacing: 10) {
                    if item.status == .testing {
                        PulsingDot(color: Color(red: 0.30, green: 0.80, blue: 0.85))
                    } else {
                        Circle()
                            .fill(item.mappedIP == nil ? Color(red: 1.00, green: 0.30, blue: 0.35) : Color(red: 0.20, green: 0.85, blue: 0.55))
                            .frame(width: 8, height: 8)
                    }
                    Text(item.server)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(palette.text)
                    Spacer()
                    if let ip = item.mappedIP {
                        Text(ip)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(palette.textHigh)
                    } else if item.status.isDone {
                        Text("connect.timeout".localized(lang))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(palette.textTertiary)
                    }
                }
                .padding(.vertical, 3)
                if item.id != checker.stunResults.last?.id {
                    Divider().background(palette.divider)
                }
            }
            HStack(spacing: 10) {
                Text("deep.stun.verdict".localized(lang))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(palette.textSecondary)
                Spacer()
                Text(stunVerdictText(checker.stunVerdict))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(stunVerdictColor(checker.stunVerdict))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(stunVerdictColor(checker.stunVerdict).opacity(0.14))
                    .clipShape(Capsule())
            }
            Text("deep.stun.note".localized(lang))
                .font(.caption)
                .foregroundColor(palette.textTertiary)
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - Cloudflare
    private var cloudflareCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("deep.cf.title".localized(lang))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            if !checker.cloudflareChecked {
                HStack {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: palette.text))
                    Text("deep.testing".localized(lang))
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }
            } else if let cf = checker.cloudflare {
                KVRow(label: "deep.cf.ip".localized(lang), value: cf.ip)
                KVRow(label: "deep.cf.colo".localized(lang), value: "\(cf.colo) · \(cf.coloCity)")
                KVRow(label: "deep.cf.loc".localized(lang), value: cf.loc)
                KVRow(label: "deep.cf.warp".localized(lang), value: cf.warp == "off" ? "deep.cf.warpOff".localized(lang) : "deep.cf.warpOn".localized(lang))
                KVRow(label: "deep.cf.proto".localized(lang), value: "\(cf.httpVersion) · \(cf.tlsVersion)")
                if let ms = cf.latencyMs {
                    KVRow(label: "deep.cf.latency".localized(lang), value: "\(ms)ms")
                }
                if cf.ip != report?.ip {
                    Text("deep.cf.split".localized(lang))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 1.00, green: 0.75, blue: 0.25))
                }
            } else {
                Text("deep.failed".localized(lang))
                    .font(.subheadline)
                    .foregroundColor(palette.textMuted)
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - RDAP
    private var rdapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("deep.rdap.title".localized(lang))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            if !checker.rdapChecked {
                HStack {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: palette.text))
                    Text("deep.testing".localized(lang))
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }
            } else if let rdap = checker.rdap {
                KVRow(label: "deep.rdap.cidr".localized(lang), value: rdap.cidr)
                KVRow(label: "deep.rdap.org".localized(lang), value: rdap.orgName)
                KVRow(label: "deep.rdap.country".localized(lang), value: rdap.country)
                if let abuse = rdap.abuseEmail {
                    KVRow(label: "deep.rdap.abuse".localized(lang), value: abuse)
                }
            } else {
                Text("deep.unsupported".localized(lang))
                    .font(.subheadline)
                    .foregroundColor(palette.textMuted)
            }
        }
        .padding(16)
        .glassCard()
    }

    private var noteCard: some View {
        Text("deep.note".localized(lang))
            .font(.caption)
            .foregroundColor(palette.textTertiary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }

    // MARK: - 小工具
    private func portDotColor(_ status: ProbeStatus) -> Color {
        switch status {
        case .ok: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .timeout, .failed: return Color(red: 1.00, green: 0.30, blue: 0.35)
        case .testing: return Color(red: 0.30, green: 0.80, blue: 0.85)
        default: return palette.textFaint
        }
    }

    private func dnsVerdictText(_ verdict: DeepQueryChecker.DNSLeakVerdict) -> String {
        switch verdict {
        case .notRun: return "-"
        case .match: return "deep.dns.ok".localized(lang)
        case .mismatch: return "deep.dns.leak".localized(lang)
        case .unknown: return "deep.unsupported".localized(lang)
        }
    }

    private func dnsVerdictColor(_ verdict: DeepQueryChecker.DNSLeakVerdict) -> Color {
        switch verdict {
        case .match: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .mismatch: return Color(red: 1.00, green: 0.30, blue: 0.35)
        case .unknown, .notRun: return palette.textMuted
        }
    }

    private func stunVerdictText(_ verdict: DeepQueryChecker.StunVerdict) -> String {
        switch verdict {
        case .notRun: return "-"
        case .consistent: return "deep.stun.ok".localized(lang)
        case .mismatch: return "deep.stun.leak".localized(lang)
        case .unreachable: return "deep.stun.unreachable".localized(lang)
        }
    }

    private func stunVerdictColor(_ verdict: DeepQueryChecker.StunVerdict) -> Color {
        switch verdict {
        case .consistent: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .mismatch: return Color(red: 1.00, green: 0.30, blue: 0.35)
        case .unreachable, .notRun: return palette.textMuted
        }
    }
}

private struct StatusPill: View {
    let label: String
    let on: Bool
    let onText: String
    let offText: String
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(on ? Color(red: 1.00, green: 0.55, blue: 0.20) : Color(red: 0.20, green: 0.85, blue: 0.55))
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(palette.textSecondary)
            Text(on ? onText : offText)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(palette.text)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(palette.surface)
        .clipShape(Capsule())
    }
}

private struct CompareValue: View {
    let text: String
    let match: Bool
    @Environment(\.themePalette) private var palette

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(match ? palette.textHigh : Color(red: 1.00, green: 0.75, blue: 0.25))
            .frame(maxWidth: .infinity, alignment: .leading)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }
}

private struct KVRow: View {
    let label: String
    let value: String
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(palette.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(palette.text)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 2)
    }
}
