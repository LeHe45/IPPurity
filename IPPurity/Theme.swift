import SwiftUI

// MARK: - 主题：深色 / 浅色 / 跟随系统
// 默认就是 Derek 发的那张参考图的样式：深色毛玻璃、地球 hero 卡、大数字、绿色完成徽标。
// 打开 App 默认就是这套深色样式，用户可以在设置里再换，选了就存本地、下次打开沿用。
enum AppTheme: String, CaseIterable, Identifiable {
    case dark
    case light
    case system

    var id: String { rawValue }

    /// 默认主题 = 参考图样式（深色）
    static var `default`: AppTheme { .dark }

    var titleKey: String {
        switch self {
        case .dark: return "theme.dark"
        case .light: return "theme.light"
        case .system: return "theme.system"
        }
    }
}

final class ThemeManager: ObservableObject {
    @AppStorage("IPPurity.theme") var theme: AppTheme = .dark

    /// 传给 .preferredColorScheme：深色/浅色强制对应 scheme，跟随系统不强制（nil）
    var preferredScheme: ColorScheme? {
        switch theme {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    /// 按生效的 colorScheme 取调色板（preferredColorScheme 已经把环境 scheme 改成生效值，
    /// 所以这里直接按传进来的 scheme 分深浅即可，三档都对得上）
    func palette(for effectiveScheme: ColorScheme) -> ThemePalette {
        effectiveScheme == .dark ? .dark : .light
    }
}

// MARK: - 调色板：界面所有颜色都从这里取，不再到处写死 .white / .black
struct ThemePalette {
    let isDark: Bool
    // 背景
    let background: Color
    let glowBlue: Color
    let glowTeal: Color
    let glowPurple: Color
    let glowOrange: Color
    let topSheen: Color
    // 卡片
    let cardTop: Color
    let cardBottom: Color
    let cardStrokeTop: Color
    let cardStrokeBottom: Color
    let cardShadow: Color
    // 文字（由深到浅）
    let text: Color
    let textHigh: Color
    let textSecondary: Color
    let textMuted: Color
    let textTertiary: Color
    let textFaint: Color
    // 表面（卡片内的小底座、输入框、胶囊按钮）
    let surface: Color
    let surfaceStrong: Color
    let surfaceSoft: Color
    let stroke: Color
    let strokeSoft: Color
    let divider: Color
    // 强调色（两主题共用同一套鲜艳色，保证结论、延迟、等级颜色深浅一致）
    let accent: Color
    let success: Color
    let warning: Color
    let danger: Color
    let teal: Color

    /// 深色 = 参考图样式：近黑底 + 毛玻璃卡片 + 白字
    static let dark = ThemePalette(
        isDark: true,
        background: Color(red: 0.02, green: 0.03, blue: 0.07),
        glowBlue: Color(red: 0.15, green: 0.45, blue: 0.9).opacity(0.40),
        glowTeal: Color(red: 0.1, green: 0.8, blue: 0.7).opacity(0.25),
        glowPurple: Color(red: 0.55, green: 0.3, blue: 0.9).opacity(0.22),
        glowOrange: Color(red: 1.0, green: 0.65, blue: 0.25).opacity(0.12),
        topSheen: Color.white.opacity(0.05),
        cardTop: Color.white.opacity(0.09),
        cardBottom: Color.white.opacity(0.04),
        cardStrokeTop: Color.white.opacity(0.22),
        cardStrokeBottom: Color.white.opacity(0.05),
        cardShadow: Color.black.opacity(0.35),
        text: .white,
        textHigh: Color.white.opacity(0.85),
        textSecondary: Color.white.opacity(0.65),
        textMuted: Color.white.opacity(0.5),
        textTertiary: Color.white.opacity(0.4),
        textFaint: Color.white.opacity(0.3),
        surface: Color.white.opacity(0.07),
        surfaceStrong: Color.white.opacity(0.10),
        surfaceSoft: Color.white.opacity(0.05),
        stroke: Color.white.opacity(0.15),
        strokeSoft: Color.white.opacity(0.07),
        divider: Color.white.opacity(0.08),
        accent: Color(red: 0.35, green: 0.62, blue: 1.0),
        success: Color(red: 0.20, green: 0.85, blue: 0.55),
        warning: Color(red: 1.00, green: 0.75, blue: 0.25),
        danger: Color(red: 1.00, green: 0.30, blue: 0.35),
        teal: Color(red: 0.30, green: 0.80, blue: 0.85)
    )

    /// 浅色：同样精致——浅底 + 白卡 + 深字，卡片、进度条、徽标、标签栏全套适配，
    /// 不是只换个底色；强调色与深色同一套，结论颜色不变
    static let light = ThemePalette(
        isDark: false,
        background: Color(red: 0.93, green: 0.95, blue: 0.98),
        glowBlue: Color(red: 0.35, green: 0.6, blue: 1.0).opacity(0.28),
        glowTeal: Color(red: 0.2, green: 0.75, blue: 0.7).opacity(0.20),
        glowPurple: Color(red: 0.6, green: 0.45, blue: 0.95).opacity(0.16),
        glowOrange: Color(red: 1.0, green: 0.7, blue: 0.3).opacity(0.14),
        topSheen: Color.white.opacity(0.55),
        cardTop: Color.white.opacity(0.92),
        cardBottom: Color.white.opacity(0.72),
        cardStrokeTop: Color.white.opacity(0.95),
        cardStrokeBottom: Color.black.opacity(0.06),
        cardShadow: Color.black.opacity(0.10),
        text: Color(red: 0.07, green: 0.09, blue: 0.15),
        textHigh: Color.black.opacity(0.85),
        textSecondary: Color.black.opacity(0.62),
        textMuted: Color.black.opacity(0.48),
        textTertiary: Color.black.opacity(0.38),
        textFaint: Color.black.opacity(0.28),
        surface: Color.black.opacity(0.045),
        surfaceStrong: Color.black.opacity(0.07),
        surfaceSoft: Color.black.opacity(0.03),
        stroke: Color.black.opacity(0.10),
        strokeSoft: Color.black.opacity(0.06),
        divider: Color.black.opacity(0.06),
        accent: Color(red: 0.15, green: 0.45, blue: 0.95),
        success: Color(red: 0.20, green: 0.85, blue: 0.55),
        warning: Color(red: 1.00, green: 0.75, blue: 0.25),
        danger: Color(red: 1.00, green: 0.30, blue: 0.35),
        teal: Color(red: 0.30, green: 0.80, blue: 0.85)
    )
}

private struct ThemePaletteKey: EnvironmentKey {
    static let defaultValue = ThemePalette.dark
}

extension EnvironmentValues {
    var themePalette: ThemePalette {
        get { self[ThemePaletteKey.self] }
        set { self[ThemePaletteKey.self] = newValue }
    }
}

// MARK: - 主题设置页（深色 / 浅色 / 跟随系统，选了就存，下次打开沿用）
struct ThemeSettingsView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.themePalette) private var palette
    @Environment(\.dismiss) private var dismiss
    var lang: AppLanguage

    var body: some View {
        NavigationStack {
            List {
                ForEach(AppTheme.allCases) { theme in
                    Button {
                        themeManager.theme = theme
                    } label: {
                        HStack(spacing: 12) {
                            ThemePreviewSwatch(theme: theme)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(theme.titleKey.localized(lang))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(palette.text)
                                if theme == .dark {
                                    Text("theme.darkNote".localized(lang))
                                        .font(.caption)
                                        .foregroundColor(palette.textTertiary)
                                }
                            }
                            Spacer()
                            if themeManager.theme == theme {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(palette.accent)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("theme.title".localized(lang))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("theme.done".localized(lang)) { dismiss() }
                }
            }
        }
    }
}

/// 主题小预览：深色 = 深底白字，浅色 = 浅底深字，跟随系统 = 一半深一半浅
private struct ThemePreviewSwatch: View {
    let theme: AppTheme

    var body: some View {
        RoundedRectangle(cornerRadius: 9)
            .fill(swatchFill)
            .frame(width: 46, height: 30)
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(Color.gray.opacity(0.25), lineWidth: 1)
            )
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(swatchBar)
                    .frame(width: 16, height: 5)
                    .padding(.leading, 7)
            }
    }

    private var swatchFill: LinearGradient {
        switch theme {
        case .dark:
            return LinearGradient(
                colors: [Color(red: 0.10, green: 0.13, blue: 0.22), Color(red: 0.03, green: 0.04, blue: 0.09)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .light:
            return LinearGradient(
                colors: [Color(red: 0.99, green: 1.0, blue: 1.0), Color(red: 0.88, green: 0.91, blue: 0.95)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .system:
            return LinearGradient(
                colors: [Color(red: 0.03, green: 0.04, blue: 0.09), Color(red: 0.88, green: 0.91, blue: 0.95)],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }

    private var swatchBar: Color {
        switch theme {
        case .dark: return Color(red: 0.35, green: 0.62, blue: 1.0)
        case .light: return Color(red: 0.15, green: 0.45, blue: 0.95)
        case .system: return Color(red: 0.35, green: 0.62, blue: 1.0)
        }
    }
}
