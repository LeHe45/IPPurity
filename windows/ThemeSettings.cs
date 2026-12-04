using System.Drawing;
using System.Text.Json;
using System.Windows.Forms;
using Microsoft.Win32;

namespace IPPurity;

/// <summary>主题三档（与 iOS Theme.swift 的 AppTheme 对应）：深色 / 浅色 / 跟随系统。</summary>
public enum AppTheme
{
    Dark,
    Light,
    System
}

/// <summary>
/// 调色板：界面所有颜色都从这里取。深色 = 参考图样式（近黑底 + 毛玻璃感卡片 + 白字）；
/// 浅色同样精致（浅底 + 白卡 + 深字），强调色（绿/琥珀/红/青蓝渐变）两主题共用同一套，
/// 结论、延迟、等级颜色深浅一致。WinForms 没有毛玻璃，卡片用纯色 + 细边框模拟。
/// </summary>
public sealed class ThemePalette
{
    public required Color Background { get; init; }
    public required Color Card { get; init; }
    public required Color CardBorder { get; init; }
    public required Color Text { get; init; }
    public required Color DimText { get; init; }
    public required Color Surface { get; init; }
    public required Color InputBackground { get; init; }
    public required Color ButtonBackground { get; init; }
    public required Color TileBackground { get; init; }
    public required Color TileAlertBackground { get; init; }

    public static readonly ThemePalette Dark = new()
    {
        Background = Color.FromArgb(0x05, 0x07, 0x0F),
        Card = Color.FromArgb(0x12, 0x18, 0x29),
        CardBorder = Color.FromArgb(40, 255, 255, 255),
        Text = Color.White,
        DimText = Color.FromArgb(140, 255, 255, 255),
        Surface = Color.FromArgb(0x1C, 0x24, 0x3A),
        InputBackground = Color.FromArgb(0x1C, 0x24, 0x3A),
        ButtonBackground = Color.FromArgb(0x1E, 0x26, 0x3D),
        TileBackground = Color.FromArgb(0x1A, 0x20, 0x33),
        TileAlertBackground = Color.FromArgb(0x2A, 0x1E, 0x12)
    };

    public static readonly ThemePalette Light = new()
    {
        Background = Color.FromArgb(0xED, 0xF0, 0xF6),
        Card = Color.White,
        CardBorder = Color.FromArgb(0xD8, 0xDE, 0xE8),
        Text = Color.FromArgb(0x10, 0x18, 0x28),
        DimText = Color.FromArgb(0x5B, 0x64, 0x72),
        Surface = Color.FromArgb(0xE8, 0xEC, 0xF3),
        InputBackground = Color.FromArgb(0xE8, 0xEC, 0xF3),
        ButtonBackground = Color.FromArgb(0xE8, 0xEC, 0xF3),
        TileBackground = Color.FromArgb(0xED, 0xF1, 0xF7),
        TileAlertBackground = Color.FromArgb(0xFD, 0xF0, 0xE3)
    };
}

/// <summary>
/// 主题设置：存 %APPDATA%/IPPurity/settings.json（{"theme":"dark"}），
/// 默认深色参考图样式；跟随系统时读 Windows 浅色/深色模式
/// （HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize\AppsUseLightTheme）。
/// </summary>
public static class ThemeSettings
{
    private static readonly string FilePath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
        "IPPurity", "settings.json");

    public static AppTheme Load()
    {
        try
        {
            if (!File.Exists(FilePath))
            {
                return AppTheme.Dark;
            }
            using var doc = JsonDocument.Parse(File.ReadAllText(FilePath));
            var value = doc.RootElement.TryGetProperty("theme", out var el)
                ? el.GetString() : null;
            return value switch
            {
                "light" => AppTheme.Light,
                "system" => AppTheme.System,
                _ => AppTheme.Dark
            };
        }
        catch
        {
            return AppTheme.Dark;
        }
    }

    public static void Save(AppTheme theme)
    {
        try
        {
            var dir = Path.GetDirectoryName(FilePath);
            if (!string.IsNullOrEmpty(dir))
            {
                Directory.CreateDirectory(dir);
            }
            var value = theme switch
            {
                AppTheme.Light => "light",
                AppTheme.System => "system",
                _ => "dark"
            };
            File.WriteAllText(FilePath, JsonSerializer.Serialize(new { theme = value }));
        }
        catch
        {
            // 设置存不下也不影响本次界面
        }
    }

    /// <summary>当前生效的调色板：跟随系统时按注册表实时判断。</summary>
    public static ThemePalette EffectivePalette(AppTheme theme) => theme switch
    {
        AppTheme.Light => ThemePalette.Light,
        AppTheme.System => SystemUsesLightTheme() ? ThemePalette.Light : ThemePalette.Dark,
        _ => ThemePalette.Dark
    };

    public static bool SystemUsesLightTheme()
    {
        try
        {
            var value = Registry.GetValue(
                @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
                "AppsUseLightTheme", 1);
            return value is int i ? i != 0 : true;
        }
        catch
        {
            return true;
        }
    }

    public static string DisplayName(AppTheme theme) => theme switch
    {
        AppTheme.Light => "浅色",
        AppTheme.System => "跟随系统",
        _ => "深色"
    };
}

/// <summary>
/// 把调色板应用到整个窗口：按颜色值匹配换色（深色值或浅色值都认得，可反复切换）。
/// 自定义绘制的控件（GradientButton、ScoreRingControl）与概率条、状态色不碰，
/// 它们用的强调色两主题共用同一套。
/// </summary>
public static class ThemeApplier
{
    public static void Apply(Form form, ThemePalette palette)
    {
        var dark = ThemePalette.Dark;
        var light = ThemePalette.Light;
        // 背景类：(深色值, 浅色值, 目标值)
        var backgrounds = new (Color Dark, Color Light, Color Target)[]
        {
            (dark.Background, light.Background, palette.Background),
            (dark.Card, light.Card, palette.Card),
            (dark.Surface, light.Surface, palette.Surface),
            (dark.InputBackground, light.InputBackground, palette.InputBackground),
            (dark.ButtonBackground, light.ButtonBackground, palette.ButtonBackground),
            (dark.TileBackground, light.TileBackground, palette.TileBackground),
            (dark.TileAlertBackground, light.TileAlertBackground, palette.TileAlertBackground)
        };
        // 文字类：白字 / 浅色深字、深色 Dim / 浅色 Dim
        var foregrounds = new (Color Dark, Color Light, Color Target)[]
        {
            (Color.White, light.Text, palette.Text),
            (dark.DimText, light.DimText, palette.DimText)
        };
        var borders = new (Color Dark, Color Light, Color Target)[]
        {
            (dark.CardBorder, light.CardBorder, palette.CardBorder)
        };
        ApplyTo(form, backgrounds, foregrounds, borders);
        form.BackColor = palette.Background;
        form.ForeColor = palette.Text;
    }

    private static void ApplyTo(Control control,
        (Color Dark, Color Light, Color Target)[] backgrounds,
        (Color Dark, Color Light, Color Target)[] foregrounds,
        (Color Dark, Color Light, Color Target)[] borders)
    {
        // 自定义绘制的控件自己管颜色，不遍历改色
        if (control is GradientButton or ScoreRingControl)
        {
            return;
        }
        foreach (var (dark, light, target) in backgrounds)
        {
            if (control.BackColor.ToArgb() == dark.ToArgb() ||
                control.BackColor.ToArgb() == light.ToArgb())
            {
                control.BackColor = target;
                break;
            }
        }
        foreach (var (dark, light, target) in foregrounds)
        {
            if (control.ForeColor.ToArgb() == dark.ToArgb() ||
                control.ForeColor.ToArgb() == light.ToArgb())
            {
                control.ForeColor = target;
                break;
            }
        }
        if (control is Button button)
        {
            foreach (var (dark, light, target) in borders)
            {
                if (button.FlatAppearance.BorderColor.ToArgb() == dark.ToArgb() ||
                    button.FlatAppearance.BorderColor.ToArgb() == light.ToArgb())
                {
                    button.FlatAppearance.BorderColor = target;
                    break;
                }
            }
        }
        if (control is TabControl tabs)
        {
            tabs.BackColor = backgrounds[0].Target;
            tabs.ForeColor = foregrounds[0].Target;
        }
        foreach (Control child in control.Controls)
        {
            ApplyTo(child, backgrounds, foregrounds, borders);
        }
    }
}
