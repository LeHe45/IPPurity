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
    /// <summary>
    /// v2.0 等级划分：只按纯度概率划分（与 IPModels.swift 的 level(forPurity:) 一致）。
    /// 85+ 纯净、60+ 良好、30+ 一般、8+ 较差、其余污染。
    /// </summary>
    public static PurityLevel LevelForPurity(int purity) => purity switch
    {
        >= 85 => PurityLevel.Pure,
        >= 60 => PurityLevel.Good,
        >= 30 => PurityLevel.Fair,
        >= 8 => PurityLevel.Poor,
        _ => PurityLevel.Polluted
    };

    /// <summary>旧版入口（按 0-100 分划分），只给旧评分用，保留兼容。</summary>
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

/// <summary>适用场景状态：可用 / 慎用 / 不建议（与 iOS 版 ScenarioStatus 一致）。</summary>
public enum ScenarioStatus
{
    Ok,       // 可用
    Caution,  // 慎用
    No        // 不建议
}

public static class ScenarioStatusExtensions
{
    public static string DisplayName(this ScenarioStatus status) => status switch
    {
        ScenarioStatus.Ok => "可用",
        ScenarioStatus.Caution => "慎用",
        ScenarioStatus.No => "不建议",
        _ => "未知"
    };

    public static Color Color(this ScenarioStatus status) => status switch
    {
        ScenarioStatus.Ok => Color.FromArgb(0x33, 0xD9, 0x8C),
        ScenarioStatus.Caution => Color.FromArgb(0xFF, 0xBF, 0x40),
        ScenarioStatus.No => Color.FromArgb(0xFF, 0x4D, 0x59),
        _ => Color.Gray
    };
}

/// <summary>适用场景的一行结果（与 iOS 版 ScenarioResult 一致）。</summary>
public sealed class ScenarioResult
{
    public required string Name { get; init; }
    public required ScenarioStatus Status { get; init; }
    public required string Reason { get; init; }
}

// MARK: - ipinfo.io（HTTPS，免 Key 免费档）：第三源，用于多源比对
public sealed class IPInfoResponse
{
    [JsonPropertyName("ip")] public string? Ip { get; set; }
    [JsonPropertyName("city")] public string? City { get; set; }
    [JsonPropertyName("region")] public string? Region { get; set; }
    [JsonPropertyName("country")] public string? Country { get; set; }
    [JsonPropertyName("loc")] public string? Loc { get; set; }
    [JsonPropertyName("org")] public string? Org { get; set; }
    [JsonPropertyName("postal")] public string? Postal { get; set; }
    [JsonPropertyName("timezone")] public string? Timezone { get; set; }

    /// <summary>loc 是 "纬度,经度" 字符串，解析成一对 double；解析失败返回 null。</summary>
    [JsonIgnore]
    public (double Lat, double Lon)? Coordinates
    {
        get
        {
            if (string.IsNullOrWhiteSpace(Loc))
            {
                return null;
            }
            var parts = Loc.Split(',');
            if (parts.Length != 2)
            {
                return null;
            }
            if (double.TryParse(parts[0].Trim(), System.Globalization.NumberStyles.Float,
                    System.Globalization.CultureInfo.InvariantCulture, out var lat)
                && double.TryParse(parts[1].Trim(), System.Globalization.NumberStyles.Float,
                    System.Globalization.CultureInfo.InvariantCulture, out var lon))
            {
                return (lat, lon);
            }
            return null;
        }
    }
}

/// <summary>一个源的原始字段（多源比对页用，不进历史记录）。</summary>
public sealed class SourceFields
{
    public string Country { get; init; } = "-";
    public string Region { get; init; } = "-";
    public string City { get; init; } = "-";
    public string Asn { get; init; } = "-";
    public string Isp { get; init; } = "-";
    public double? Latitude { get; init; }
    public double? Longitude { get; init; }
}

/// <summary>三个源的原始数据（用于比对页展示）。</summary>
public sealed class SourceBreakdown
{
    public required SourceFields Who { get; init; }
    public required SourceFields Api { get; init; }
    public required SourceFields Info { get; init; }
}

/// <summary>
/// 一次 IP 纯度检测的完整报告（与 IPModels.swift 的 IPReport 对应）。
/// v2.0：界面唯一的数据来源是三个概率（纯度 / 机房 / 代理），所有结论都从它们算，
/// 同一份报告里不可能出现上面一个数、下面另一个数的情况。概率是估算值，不是实测统计。
/// </summary>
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

    // MARK: - 概率（界面唯一的数据来源，与 IPModels.swift 逐行对应）

    /// <summary>
    /// 机房概率：ip-api 明确报机房为 95；
    /// 没报但运营商 / ASN 像是云厂商 / 机房段为 80；否则 5。
    /// </summary>
    [JsonIgnore]
    public int HostingProbability
    {
        get
        {
            if (IsHosting) return 95;
            if (LooksLikeDatacenter(Org, Isp, Asn)) return 80;
            return 5;
        }
    }

    /// <summary>代理概率：ip-api 报代理为 95，否则 5。</summary>
    [JsonIgnore]
    public int ProxyProbability => IsProxy ? 95 : 5;

    /// <summary>
    /// 纯度概率：干净住宅 95；移动网络 75；疑似机房段 45；
    /// 机房 10；代理 5；代理 + 机房 3。
    /// </summary>
    [JsonIgnore]
    public int PurityProbability
    {
        get
        {
            if (IsProxy) return IsHosting ? 3 : 5;
            if (IsHosting) return 10;
            if (LooksLikeDatacenter(Org, Isp, Asn)) return 45;
            if (IsMobile) return 75;
            return 95;
        }
    }

    /// <summary>
    /// 统一判断：接口明确报机房，或运营商 / ASN 像是云厂商 / 机房段。
    /// 界面所有结论（结论、类型、机房卡、场景）都从它算，不许各说各的。
    /// 数字（机房概率 95/80/5、纯度 45）负责表达把握大小，文字只下结论。
    /// </summary>
    [JsonIgnore]
    public bool IsDatacenter => IsHosting || LooksLikeDatacenter(Org, Isp, Asn);

    /// <summary>疑似机房段：运营商 / 机构名 / ASN 里出现云厂商、机房关键词（关键词表照抄 iOS 版）。</summary>
    public static bool LooksLikeDatacenter(string org, string isp, string asn)
    {
        var text = $"{org} {isp} {asn}".ToLowerInvariant();
        string[] keywords =
        {
            "amazon", "google", "microsoft", "azure", "alibaba", "aliyun",
            "tencent", "cloud", "digitalocean", "linode", "vultr", "ovh",
            "hetzner", "choopa", "datacenter", "data center", "hosting",
            "server", "oracle", "akamai", "cloudflare", "leaseweb",
            "upcloud", "kamatera", "contabo", "dedicated", "colocation",
        };
        foreach (var keyword in keywords)
        {
            if (text.Contains(keyword, StringComparison.Ordinal))
            {
                return true;
            }
        }
        return false;
    }

    /// <summary>等级：只按纯度概率划分。</summary>
    [JsonIgnore]
    public PurityLevel Level => PurityLevelExtensions.LevelForPurity(PurityProbability);

    /// <summary>一句话结论。</summary>
    [JsonIgnore]
    public string Verdict
    {
        get
        {
            if (IsProxy) return "检测到代理出口，多数平台会重点审查。";
            if (IsDatacenter) return "机房 IP，适合跑服务，不适合需要真人环境的场景。";
            if (IsMobile) return "移动网络 IP，纯度中等，日常使用没问题。";
            return "干净的住宅 IP，适用面广。";
        }
    }

    /// <summary>适用场景：AI / 电商 / 视频 / 游戏（规则照抄 IPModels.swift 的 scenarios）。</summary>
    [JsonIgnore]
    public IReadOnlyList<ScenarioResult> Scenarios
    {
        get
        {
            var hosting = HostingProbability;
            return new[]
            {
                new ScenarioResult
                {
                    Name = "AI 工具",
                    Status = IsProxy ? ScenarioStatus.No : (hosting >= 80 ? ScenarioStatus.Caution : ScenarioStatus.Ok),
                    Reason = IsProxy
                        ? "代理出口常被 AI 服务拦截"
                        : (hosting >= 80 ? "机房 IP 可能触发 AI 服务的人机验证" : "干净 IP，AI 服务通常直接放行")
                },
                new ScenarioResult
                {
                    Name = "电商平台",
                    Status = IsProxy ? ScenarioStatus.No : (IsDatacenter ? ScenarioStatus.No : (IsMobile ? ScenarioStatus.Caution : ScenarioStatus.Ok)),
                    Reason = IsProxy
                        ? "代理 IP 容易触发电商风控"
                        : (IsDatacenter
                            ? "电商风控严格，机房 IP 容易封号"
                            : (IsMobile ? "移动 IP 偶发验证" : "干净 IP，风控通过率高"))
                },
                new ScenarioResult
                {
                    Name = "视频流媒体",
                    Status = IsProxy ? ScenarioStatus.Caution : (IsDatacenter ? ScenarioStatus.Caution : ScenarioStatus.Ok),
                    Reason = IsProxy
                        ? "代理可能影响地区解锁"
                        : (IsDatacenter ? "机房 IP 部分流媒体会限速或屏蔽" : "网络干净，播放稳定")
                },
                new ScenarioResult
                {
                    Name = "游戏娱乐",
                    Status = (IsProxy || IsDatacenter) ? ScenarioStatus.Caution : ScenarioStatus.Ok,
                    Reason = (IsProxy || IsDatacenter)
                        ? "机房或代理可能影响延迟与账号安全"
                        : "延迟与风控影响小"
                },
            };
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
            if (IsDatacenter) return "机房 / 数据中心";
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

    // MARK: - 旧版遗留（不再主展示，只保留以免历史版本编译断链）

    /// <summary>旧评分：100 分起扣（代理 -50、机房 -40、移动 -10，最低 0 分）。</summary>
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

    /// <summary>旧扣分明细。</summary>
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
}
