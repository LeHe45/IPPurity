using System.Drawing;
using System.Text.Json.Serialization;

namespace IPPurity;

/// <summary>纯度等级（五档，与 iOS / 网页版完全一致）。</summary>
public enum PurityLevel
{
    Pure,      // 纯净
    Good,      // 良好
    Fair,      // 一般
    Poor,      // 较差
    Polluted   // 污染
}

public static class PurityLevelExtensions
{
    public static PurityLevel LevelFor(int score) => score switch
    {
        >= 90 => PurityLevel.Pure,
        >= 70 => PurityLevel.Good,
        >= 50 => PurityLevel.Fair,
        >= 30 => PurityLevel.Poor,
        _ => PurityLevel.Polluted
    };

    public static string DisplayName(this PurityLevel level) => level switch
    {
        PurityLevel.Pure => "纯净",
        PurityLevel.Good => "良好",
        PurityLevel.Fair => "一般",
        PurityLevel.Poor => "较差",
        PurityLevel.Polluted => "污染",
        _ => "未知"
    };

    /// <summary>等级颜色：纯净 #33D98C、良好 #4DCCDA、一般 #FFBF40、较差 #FF8C33、污染 #FF4D59。</summary>
    public static Color Color(this PurityLevel level) => level switch
    {
        PurityLevel.Pure => Color.FromArgb(0x33, 0xD9, 0x8C),
        PurityLevel.Good => Color.FromArgb(0x4D, 0xCC, 0xDA),
        PurityLevel.Fair => Color.FromArgb(0xFF, 0xBF, 0x40),
        PurityLevel.Poor => Color.FromArgb(0xFF, 0x8C, 0x33),
        PurityLevel.Polluted => Color.FromArgb(0xFF, 0x4D, 0x59),
        _ => Color.Gray
    };

    public static string Advice(this PurityLevel level) => level switch
    {
        PurityLevel.Pure => "非常干净的住宅 IP，大多数平台都会放行。",
        PurityLevel.Good => "整体干净，个别风控严格的平台可能多一道验证。",
        PurityLevel.Fair => "有一定机房或代理特征，部分平台可能限流或弹验证。",
        PurityLevel.Poor => "机房 / 代理特征明显，很多平台会拦截或要求验证。",
        PurityLevel.Polluted => "高风险 IP，建议换回干净的住宅网络后再试。",
        _ => string.Empty
    };
}

/// <summary>一次 IP 纯度检测的完整报告（与 IPModels.swift 的 IPReport 对应）。</summary>
public sealed class IPReport
{
    public string Ip { get; set; } = "-";
    public string Country { get; set; } = "-";
    public string CountryCode { get; set; } = string.Empty;
    public string Region { get; set; } = "-";
    public string City { get; set; } = "-";
    public string Zip { get; set; } = "-";
    public double? Latitude { get; set; }
    public double? Longitude { get; set; }
    public string Timezone { get; set; } = "-";
    public string Isp { get; set; } = "-";
    public string Org { get; set; } = "-";
    public string Asn { get; set; } = "-";
    public bool IsProxy { get; set; }
    public bool IsHosting { get; set; }
    public bool IsMobile { get; set; }
    public DateTime CheckedAt { get; set; } = DateTime.Now;

    /// <summary>纯度评分：100 分起扣，代理 -50、机房 -40、移动 -10，最低 0 分。</summary>
    [JsonIgnore]
    public int Score
    {
        get
        {
            var s = 100;
            if (IsProxy) s -= 50;
            if (IsHosting) s -= 40;
            if (IsMobile) s -= 10;
            return Math.Max(0, s);
        }
    }

    [JsonIgnore]
    public PurityLevel Level => PurityLevelExtensions.LevelFor(Score);

    /// <summary>扣分明细（界面展示用）。</summary>
    [JsonIgnore]
    public IReadOnlyList<(string Title, int Points)> Deductions
    {
        get
        {
            var items = new List<(string, int)>();
            if (IsProxy) items.Add(("检测到代理 / VPN / Tor 出口", 50));
            if (IsHosting) items.Add(("机房 / 数据中心 IP", 40));
            if (IsMobile) items.Add(("移动蜂窝网络", 10));
            return items;
        }
    }

    [JsonIgnore]
    public string LocationText
    {
        get
        {
            var parts = new[] { Country, Region, City }
                .Where(p => !string.IsNullOrWhiteSpace(p) && p != "-");
            var text = string.Join(" · ", parts);
            return string.IsNullOrEmpty(text) ? "-" : text;
        }
    }

    [JsonIgnore]
    public string IpTypeText
    {
        get
        {
            if (IsHosting) return "机房 / 数据中心";
            if (IsMobile) return "移动网络";
            if (IsProxy) return "代理出口";
            return "家庭宽带 / 住宅";
        }
    }

    [JsonIgnore]
    public string CoordinateText =>
        Latitude.HasValue && Longitude.HasValue
            ? $"{Latitude.Value:F2}, {Longitude.Value:F2}"
            : "-";
}
