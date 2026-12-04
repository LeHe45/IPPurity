import SwiftUI

/// 连通性页：按地区分组，每组标题实时显示“可达 X/Y · 平均 Zms”，带刷新；
/// 每行 3 轮探测，圆点逐个亮起，延迟数字平滑出现，按延迟着色。
struct ConnectivityView: View {
    @ObservedObject var checker: ConnectivityChecker
    var lang: AppLanguage
    @Environment(\.themePalette) private var palette
    @State private var appeared = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                summaryCard
                ForEach(ProbeRegion.allCases) { region in
                    regionSection(region)
                }
                latencySection
                noteCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .task {
            // 实时循环随 App 启动（ContentView 里已经 startLive 了），这里只保证在跑；
            // 离开本页不停（首页 hero 卡要一直显示最新数字），切后台才由 App 层停掉
            checker.startLive()
        }
        .onAppear { appeared = true }
    }

    // MARK: - 总览
    private var summaryCard: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("connect.title".localized(lang))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(palette.text)
                    Text("connect.subtitle".localized(lang))
                        .font(.system(size: 12))
                        .foregroundColor(palette.textMuted)
                }
                Spacer()
                Button {
                    Task { await checker.runAll() }
                } label: {
                    Label("connect.retest".localized(lang), systemImage: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.surfaceStrong)
                        .clipShape(Capsule())
                }
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(checker.totalReachable)/\(checker.totalCount)")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(palette.text)
                        .contentTransition(.numericText())
                    Text("connect.reachable".localized(lang))
                        .font(.caption)
                        .foregroundColor(palette.textMuted)
                }
                Spacer()
                if checker.isRunning {
                    PulsingDot(color: Color(red: 0.20, green: 0.85, blue: 0.55))
                    Text("connect.live".localized(lang)
                        .replacingOccurrences(of: "{n}", with: "\(checker.liveCycle + 1)"))
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                        .contentTransition(.numericText())
                } else if checker.started {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(Color(red: 0.20, green: 0.85, blue: 0.55))
                    Text("connect.done".localized(lang))
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 地区分组
    private func regionSection(_ region: ProbeRegion) -> some View {
        let stats = checker.stats(for: region)
        let items = checker.platforms(in: region)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(region.flag)
                    .font(.system(size: 20))
                Text(region.displayName(lang))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(palette.text)
                Text("connect.groupStats".localized(lang)
                    .replacingOccurrences(of: "{x}", with: "\(stats.reachable)")
                    .replacingOccurrences(of: "{y}", with: "\(stats.total)")
                    .replacingOccurrences(of: "{z}", with: stats.avgMs.map { "\($0)" } ?? "-"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(palette.textSecondary)
                    .contentTransition(.numericText())
                Spacer()
                Button {
                    Task { await checker.runRegion(region) }
                } label: {
                    Label("connect.refresh".localized(lang), systemImage: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(palette.textHigh)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.surface)
                        .clipShape(Capsule())
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, platform in
                    PlatformCard(platform: platform, lang: lang)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 12)
                        .animation(
                            .easeOut(duration: 0.35).delay(min(Double(index) * 0.04, 0.4)),
                            value: appeared
                        )
                }
            }
        }
    }

    // MARK: - 全球延迟
    private var latencySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("latency.title".localized(lang))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(palette.text)
                Spacer()
                if checker.isLatencyRunning {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: palette.text))
                }
            }
            Text("latency.subtitle".localized(lang))
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
            ForEach(checker.latencyTargets) { target in
                HStack(spacing: 10) {
                    Text(target.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(palette.text)
                    Text(target.region)
                        .font(.caption)
                        .foregroundColor(palette.textMuted)
                    Spacer()
                    if target.status == .testing {
                        PulsingDot(color: Color(red: 0.30, green: 0.80, blue: 0.85))
                    }
                    if let ms = target.latencyMs {
                        Text("\(ms)ms")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(latencyColor(ms))
                            .contentTransition(.numericText())
                    } else if target.status.isDone {
                        Text(target.status == .failed
                            ? "connect.failed".localized(lang)
                            : target.status == .restricted
                                ? "connect.restricted".localized(lang)
                                : "connect.timeout".localized(lang))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(palette.textTertiary)
                    } else if target.status != .testing {
                        Text("-")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(palette.textFaint)
                    }
                }
                .padding(.vertical, 4)
                if target.id != checker.latencyTargets.last?.id {
                    Divider().background(palette.divider)
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private var noteCard: some View {
        Text("connect.note".localized(lang))
            .font(.caption)
            .foregroundColor(palette.textTertiary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }

    private func latencyColor(_ ms: Int) -> Color {
        switch LatencyGrade.grade(for: ms) {
        case .fast: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .medium: return Color(red: 1.00, green: 0.75, blue: 0.25)
        case .slow: return Color(red: 1.00, green: 0.45, blue: 0.25)
        }
    }
}

// MARK: - 平台卡片：名字 + 3 个轮次圆点 + 延迟数字
private struct PlatformCard: View {
    let platform: PlatformProbe
    var lang: AppLanguage
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(platform.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                // 重测时数字不断档：上一轮的中位数一直留着，旁边多一个呼吸点表示正在刷新
                if platform.status == .testing {
                    PulsingDot(color: Color(red: 0.30, green: 0.80, blue: 0.85))
                }
                if let ms = platform.medianMs {
                    Text("\(ms)ms")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(colorFor(ms))
                        .contentTransition(.numericText())
                        .animation(.easeInOut(duration: 0.3), value: platform.medianMs)
                } else if platform.status == .restricted {
                    Text("connect.restricted".localized(lang))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(red: 1.00, green: 0.75, blue: 0.25))
                } else if platform.status == .failed {
                    Text("connect.failed".localized(lang))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(red: 1.00, green: 0.45, blue: 0.25))
                } else if platform.status.isDone {
                    Text("connect.timeout".localized(lang))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(palette.textTertiary)
                } else {
                    Text("-")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(palette.textFaint)
                }
            }
            // 3 轮圆点：每跑完一轮亮一个
            HStack(spacing: 5) {
                ForEach(0..<PlatformCatalog.roundsPerPlatform, id: \.self) { round in
                    RoundDot(roundValue: round < platform.rounds.count ? platform.rounds[round] : nil,
                             isCurrent: platform.probingRound == round)
                }
                Spacer()
                if platform.status == .restricted {
                    Text("connect.restrictedShort".localized(lang))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(red: 1.00, green: 0.75, blue: 0.25))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(red: 1.00, green: 0.75, blue: 0.25).opacity(0.15))
                        .clipShape(Capsule())
                }
            }
        }
        .padding(12)
        .background(palette.surfaceSoft)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(palette.strokeSoft, lineWidth: 1)
        )
    }

    private func colorFor(_ ms: Int) -> Color {
        switch LatencyGrade.grade(for: ms) {
        case .fast: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .medium: return Color(red: 1.00, green: 0.75, blue: 0.25)
        case .slow: return Color(red: 1.00, green: 0.45, blue: 0.25)
        }
    }
}

/// 一轮的圆点：没跑灰色，跑出来按延迟着色，正在跑的那轮呼吸闪烁
private struct RoundDot: View {
    let roundValue: Int?
    let isCurrent: Bool
    @Environment(\.themePalette) private var palette
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(dotColor)
            .frame(width: 7, height: 7)
            .scaleEffect(isCurrent && pulse ? 1.5 : 1.0)
            .opacity(dotOpacity)
            .shadow(color: dotColor.opacity(isCurrent ? 0.8 : 0), radius: 4, x: 0, y: 0)
            .onAppear {
                if isCurrent {
                    withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                        pulse.toggle()
                    }
                }
            }
    }

    private var dotColor: Color {
        guard let value = roundValue else {
            return isCurrent ? Color(red: 0.30, green: 0.80, blue: 0.85) : palette.textFaint
        }
        if value < 0 { return Color(red: 1.00, green: 0.30, blue: 0.35) }
        switch LatencyGrade.grade(for: value) {
        case .fast: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .medium: return Color(red: 1.00, green: 0.75, blue: 0.25)
        case .slow: return Color(red: 1.00, green: 0.45, blue: 0.25)
        }
    }

    private var dotOpacity: Double {
        if roundValue == nil && !isCurrent { return 0.5 }
        return 1.0
    }
}

/// 呼吸圆点（测试中）
struct PulsingDot: View {
    let color: Color
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .scaleEffect(pulse ? 1.5 : 1.0)
            .opacity(pulse ? 0.5 : 1.0)
            .shadow(color: color.opacity(0.8), radius: 4, x: 0, y: 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    pulse.toggle()
                }
            }
    }
}
