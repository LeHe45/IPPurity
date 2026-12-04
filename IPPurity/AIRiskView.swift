import SwiftUI

/// AI 风险检测页：Claude 与 GPT 各一张卡，端点实测 + 本机评估分
struct AIRiskView: View {
    @ObservedObject var checker: AIRiskChecker
    @ObservedObject var ipChecker: IPChecker
    var lang: AppLanguage

    private var report: IPReport? { ipChecker.report }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerCard
                if let claude = checker.claude {
                    serviceCard(claude, icon: "sparkles", tint: Color(red: 0.85, green: 0.55, blue: 0.35))
                }
                if let gpt = checker.gpt {
                    serviceCard(gpt, icon: "brain.head.profile", tint: Color(red: 0.30, green: 0.80, blue: 0.85))
                }
                if checker.claude == nil && checker.gpt == nil {
                    emptyCard
                }
                noteCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .task(id: ipChecker.report?.ip) {
            if let report = ipChecker.report {
                await checker.runAll(report: report)
            }
        }
    }

    private var headerCard: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ai.title".localized(lang))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("ai.subtitle".localized(lang))
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.55))
                }
                Spacer()
                Button {
                    Task { await checker.runAll(report: report) }
                } label: {
                    Label("connect.retest".localized(lang), systemImage: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Capsule())
                }
                .disabled(checker.isRunning)
                .opacity(checker.isRunning ? 0.5 : 1)
            }
            if let report = report {
                HStack(spacing: 10) {
                    Text("ai.ipAttributes".localized(lang))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.65))
                    Spacer()
                    Text(report.ipTypeText(lang: lang))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Capsule())
                    if report.isProxy {
                        Text("tile.proxy".localized(lang))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(red: 1.00, green: 0.30, blue: 0.35))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color(red: 1.00, green: 0.30, blue: 0.35).opacity(0.15))
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private var emptyCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
            Text("ai.testing".localized(lang))
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .glassCard()
    }

    private func serviceCard(_ assessment: AIRiskAssessment, icon: String, tint: Color) -> some View {
        let titleKey = assessment.service == .claude ? "ai.claude" : "ai.gpt"
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Text(titleKey.localized(lang))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                // 本机评估分
                if let score = assessment.score {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(score)")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundColor(riskColor(assessment.level))
                            .contentTransition(.numericText())
                        Text("ai.localScore".localized(lang))
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.5))
                    }
                } else {
                    Text("ai.risk.unknown".localized(lang))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white.opacity(0.5))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())
                }
            }
            // 风险等级 + 建议
            HStack(alignment: .top, spacing: 10) {
                Text(assessment.level.displayName(lang))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(riskColor(assessment.level))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(riskColor(assessment.level).opacity(0.14))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(riskColor(assessment.level).opacity(0.35), lineWidth: 1))
                Text(assessment.adviceKey.localized(lang))
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.85))
            }
            Divider().background(Color.white.opacity(0.08))
            // 端点实测
            ForEach(assessment.endpoints) { endpoint in
                HStack(spacing: 10) {
                    if endpoint.status == .testing {
                        PulsingDot(color: Color(red: 0.30, green: 0.80, blue: 0.85))
                    } else {
                        Circle()
                            .fill(endpointDotColor(endpoint))
                            .frame(width: 8, height: 8)
                    }
                    Text(endpoint.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    if endpoint.challenged {
                        Text("ai.challenged".localized(lang))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(red: 1.00, green: 0.55, blue: 0.20))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(red: 1.00, green: 0.55, blue: 0.20).opacity(0.15))
                            .clipShape(Capsule())
                    } else if let ms = endpoint.latencyMs {
                        Text("\(ms)ms")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(endpoint.status == .ok ? Color(red: 0.20, green: 0.85, blue: 0.55) : .white.opacity(0.7))
                            .contentTransition(.numericText())
                    } else if endpoint.status.isDone {
                        Text(endpointStatusText(endpoint.status))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
                .padding(.vertical, 3)
                if endpoint.id != assessment.endpoints.last?.id {
                    Divider().background(Color.white.opacity(0.06))
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private var noteCard: some View {
        Text("ai.note".localized(lang))
            .font(.caption)
            .foregroundColor(.white.opacity(0.4))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }

    private func riskColor(_ level: AIRiskLevel) -> Color {
        switch level {
        case .low: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .medium: return Color(red: 1.00, green: 0.75, blue: 0.25)
        case .high: return Color(red: 1.00, green: 0.30, blue: 0.35)
        case .unknown: return .white.opacity(0.5)
        }
    }

    private func endpointDotColor(_ endpoint: AIEndpointResult) -> Color {
        if endpoint.challenged { return Color(red: 1.00, green: 0.55, blue: 0.20) }
        switch endpoint.status {
        case .ok: return Color(red: 0.20, green: 0.85, blue: 0.55)
        case .restricted: return Color(red: 1.00, green: 0.75, blue: 0.25)
        case .timeout, .failed: return Color(red: 1.00, green: 0.30, blue: 0.35)
        default: return .white.opacity(0.3)
        }
    }

    private func endpointStatusText(_ status: ProbeStatus) -> String {
        switch status {
        case .timeout: return "connect.timeout".localized(lang)
        case .restricted: return "connect.restricted".localized(lang)
        case .failed: return "deep.failed".localized(lang)
        default: return "-"
        }
    }
}
