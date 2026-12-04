import SwiftUI

// MARK: - 磨砂玻璃卡片：顶部高光 + 柔和投影（颜色全部走调色板，深浅主题都对）
struct GlassCardModifier: ViewModifier {
    @Environment(\.themePalette) private var palette

    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    colors: [palette.cardTop, palette.cardBottom],
                    startPoint: .top, endPoint: .bottom
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(
                        LinearGradient(
                            colors: [palette.cardStrokeTop, palette.cardStrokeBottom],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: palette.cardShadow, radius: 16, x: 0, y: 8)
    }
}

extension View {
    func glassCard() -> some View {
        modifier(GlassCardModifier())
    }
}

// MARK: - 卡片标题行：小图标 + 标题（参考图里“纯度概览 / IP 信息 / 风险检测”那种）
struct CardTitleRow: View {
    let icon: String
    let title: String
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(palette.textSecondary)
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
            Spacer()
        }
    }
}

// MARK: - 地球：渐变 + 光晕自己画（本地绘制，不从网上拉图）
struct EarthView: View {
    var size: CGFloat = 220

    /// 固定种子的城市灯光点：每次渲染同一批点，不闪烁、不跳变
    private static let lights: [(x: CGFloat, y: CGFloat, r: CGFloat, o: Double)] = {
        var seed: UInt64 = 0x9E3779B97F4A7C15
        var pts: [(CGFloat, CGFloat, CGFloat, Double)] = []
        for _ in 0..<70 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let a = Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
            let b = Double((seed >> 11) & 0xFFFFFF) / Double(0xFFFFFF)
            let c = Double(seed & 0xFFFF) / Double(0xFFFF)
            let angle = a * 2 * Double.pi
            let radius = sqrt(b) * 0.46
            pts.append((
                CGFloat(0.5 + cos(angle) * radius),
                CGFloat(0.5 + sin(angle) * radius),
                CGFloat(1.0 + c * 1.6),
                0.35 + c * 0.6
            ))
        }
        return pts
    }()

    var body: some View {
        ZStack {
            // 外层光晕
            Circle()
                .fill(Color(red: 0.35, green: 0.6, blue: 1.0).opacity(0.35))
                .frame(width: size * 0.92, height: size * 0.92)
                .blur(radius: 28)
            // 球体：深蓝径向渐变
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.28, green: 0.48, blue: 0.88),
                            Color(red: 0.07, green: 0.16, blue: 0.42),
                            Color(red: 0.02, green: 0.05, blue: 0.15),
                        ],
                        center: UnitPoint(x: 0.62, y: 0.32),
                        startRadius: size * 0.05,
                        endRadius: size * 0.55
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    // 城市灯光（只画在亮面一侧：右侧偏多）
                    ZStack {
                        ForEach(Array(Self.lights.enumerated()), id: \.offset) { _, p in
                            Circle()
                                .fill(Color(red: 1.0, green: 0.9, blue: 0.65).opacity(p.o))
                                .frame(width: p.r * 2, height: p.r * 2)
                                .position(x: p.x * size, y: p.y * size)
                        }
                    }
                    .clipShape(Circle())
                )
                .overlay(
                    // 夜半球：左下暗角
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.clear, Color.black.opacity(0.55)],
                                center: UnitPoint(x: 0.25, y: 0.75),
                                startRadius: size * 0.1,
                                endRadius: size * 0.55
                            )
                        )
                )
                .overlay(
                    // 大气层边缘高光
                    Circle()
                        .stroke(Color(red: 0.55, green: 0.8, blue: 1.0).opacity(0.9), lineWidth: 2)
                        .blur(radius: 1)
                )
                .overlay(
                    // 右上亮面反光
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.28), Color.clear],
                                center: .center,
                                startRadius: 0,
                                endRadius: size * 0.28
                            )
                        )
                        .frame(width: size * 0.55, height: size * 0.4)
                        .offset(x: size * 0.18, y: -size * 0.26)
                        .blur(radius: 6)
                )
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 概率行：名称 + 百分比 + 进度条
struct ProbabilityRow: View {
    let title: String
    let value: Int
    let color: Color
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(palette.textHigh)
                Spacer()
                Text("\(value)%")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.surfaceStrong)
                        .frame(height: 8)
                    Capsule()
                        .fill(color)
                        .frame(width: geo.size.width * CGFloat(value) / 100, height: 8)
                        .shadow(color: color.opacity(0.5), radius: 6, x: 0, y: 0)
                }
            }
            .frame(height: 8)
        }
    }
}

// MARK: - 概率小格：三列并排用（名称 + 大百分比 + 细进度条）
struct ProbabilityCell: View {
    let title: String
    let value: Int
    let color: Color
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(palette.textSecondary)
            Text("\(value)%")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor(color)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.surfaceStrong)
                        .frame(height: 5)
                    Capsule()
                        .fill(color)
                        .frame(width: geo.size.width * CGFloat(value) / 100, height: 5)
                        .shadow(color: color.opacity(0.5), radius: 4, x: 0, y: 0)
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 适用场景行：名称 + 状态 + 一句话原因
struct ScenarioRow: View {
    let result: ScenarioResult
    let lang: AppLanguage
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(result.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(palette.text)
                Text(result.reason)
                    .font(.system(size: 13))
                    .foregroundColor(palette.textMuted)
                    .lineLimit(2)
            }
            Spacer()
            Text(result.status.displayName(lang))
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(result.status.color)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(result.status.color.opacity(0.14))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(result.status.color.opacity(0.35), lineWidth: 1))
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 适用场景小格：2×2 网格用（名称 + 状态 + 一句话原因）
struct ScenarioCell: View {
    let result: ScenarioResult
    let lang: AppLanguage
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(result.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(palette.text)
                Spacer()
                Text(result.status.displayName(lang))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(result.status.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(result.status.color.opacity(0.14))
                    .clipShape(Capsule())
            }
            Text(result.reason)
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(palette.surfaceSoft)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(palette.strokeSoft, lineWidth: 1)
        )
    }
}

// MARK: - 评分圆环：刻度盘 + 光晕 + 数字滚动（旧版遗留，不再展示）
struct ScoreRingView: View {
    let score: Int
    let level: PurityLevel
    var size: CGFloat = 216
    @State private var progress: CGFloat = 0
    @State private var animatedScore: CGFloat = 0

    private var ringSize: CGFloat { size }
    private var lineWidth: CGFloat { max(10, size * 0.074) }

    var body: some View {
        ZStack {
            // 刻度盘
            ZStack {
                ForEach(0..<60, id: \.self) { i in
                    VStack {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.white.opacity(i % 5 == 0 ? 0.35 : 0.12))
                            .frame(width: i % 5 == 0 ? 2 : 1, height: i % 5 == 0 ? 10 : 6)
                        Spacer()
                    }
                    .frame(width: ringSize * 1.17, height: ringSize * 1.17)
                    .rotationEffect(.degrees(Double(i) * 6))
                }
            }
            // 光晕
            Circle()
                .fill(level.color.opacity(0.28))
                .frame(width: ringSize * 0.86, height: ringSize * 0.86)
                .blur(radius: 28)
            // 轨道
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
                .frame(width: ringSize, height: ringSize)
            // 进度弧 + 辉光
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [level.color.opacity(0.5), level.color]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: ringSize, height: ringSize)
                .shadow(color: level.color.opacity(0.55), radius: 12, x: 0, y: 0)
                .animation(.easeOut(duration: 1.0), value: progress)
            // 中央数字
            VStack(spacing: 6) {
                Text("\(Int(animatedScore))")
                    .font(.system(size: ringSize * 0.30, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, .white.opacity(0.85)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                HStack(spacing: 6) {
                    Image(systemName: levelIcon)
                        .font(.system(size: 14, weight: .bold))
                    Text(level.rawValue)
                        .font(.system(size: ringSize * 0.088, weight: .bold, design: .rounded))
                }
                .foregroundColor(level.color)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(level.color.opacity(0.14))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(level.color.opacity(0.35), lineWidth: 1))
                Text("纯度评分 / 100")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .frame(width: ringSize * 1.19, height: ringSize * 1.19)
        .onAppear {
            withAnimation(.easeOut(duration: 1.0)) {
                progress = CGFloat(score) / 100
                animatedScore = CGFloat(score)
            }
        }
        #if os(macOS)
        .onChange(of: score) { newValue in
            withAnimation(.easeOut(duration: 1.0)) {
                progress = CGFloat(newValue) / 100
                animatedScore = CGFloat(newValue)
            }
        }
        #else
        .onChange(of: score) { _, newValue in
            withAnimation(.easeOut(duration: 1.0)) {
                progress = CGFloat(newValue) / 100
                animatedScore = CGFloat(newValue)
            }
        }
        #endif
    }

    private var levelIcon: String {
        switch level {
        case .pure: return "checkmark.seal.fill"
        case .good: return "checkmark.shield.fill"
        case .fair: return "exclamationmark.shield.fill"
        case .poor: return "exclamationmark.triangle.fill"
        case .polluted: return "xmark.shield.fill"
        }
    }
}

// MARK: - 详情小卡片：图标底座 + 警示 tint
struct InfoTile: View {
    let icon: String
    let title: String
    let value: String
    var alert: Bool = false
    @Environment(\.themePalette) private var palette

    private var iconColor: Color {
        alert ? .orange : Color(red: 0.45, green: 0.85, blue: 0.8)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(iconColor)
                    .frame(width: 26, height: 26)
                    .background(iconColor.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Text(title)
                    .font(.caption)
                    .foregroundColor(palette.textMuted)
            }
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(alert ? .orange : palette.text)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(alert ? Color.orange.opacity(0.10) : palette.surfaceSoft)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(alert ? Color.orange.opacity(0.35) : palette.strokeSoft, lineWidth: 1)
        )
    }
}

// MARK: - 按钮样式
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
            .padding(.vertical, 13)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.1, green: 0.75, blue: 0.65), Color(red: 0.25, green: 0.5, blue: 1.0)],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: Color(red: 0.1, green: 0.7, blue: 0.8).opacity(0.45), radius: 12, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SecondaryButtonBody(configuration: configuration)
    }
}

private struct SecondaryButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.themePalette) private var palette

    var body: some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(palette.text)
            .padding(.vertical, 13)
            .background(palette.surfaceStrong)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.stroke, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
    }
}
