using System.Net.Http;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace IPPurity;

// MARK: - ipwho.is（HTTPS，免 Key）：地理 + ASN
internal sealed class IPWhoResponse
{
    [JsonPropertyName("ip")] public string? Ip { get; set; }
    [JsonPropertyName("success")] public bool? Success { get; set; }
    [JsonPropertyName("country")] public string? Country { get; set; }
    [JsonPropertyName("country_code")] public string? CountryCode { get; set; }
    [JsonPropertyName("region")] public string? Region { get; set; }
    [JsonPropertyName("city")] public string? City { get; set; }
    [JsonPropertyName("postal")] public string? Postal { get; set; }
    [JsonPropertyName("latitude")] public double? Latitude { get; set; }
    [JsonPropertyName("longitude")] public double? Longitude { get; set; }
    [JsonPropertyName("timezone")] public IPWhoTimezone? Timezone { get; set; }
    [JsonPropertyName("connection")] public IPWhoConnection? Connection { get; set; }

    internal sealed class IPWhoTimezone
    {
        [JsonPropertyName("id")] public string? Id { get; set; }
    }

    internal sealed class IPWhoConnection
    {
        [JsonPropertyName("asn")] public int? Asn { get; set; }
        [JsonPropertyName("org")] public string? Org { get; set; }
        [JsonPropertyName("isp")] public string? Isp { get; set; }
    }
}

// MARK: - ip-api.com（免费）：代理 / 机房 / 移动检测
internal sealed class IPApiResponse
{
    [JsonPropertyName("status")] public string? Status { get; set; }
    [JsonPropertyName("message")] public string? Message { get; set; }
    [JsonPropertyName("country")] public string? Country { get; set; }
    [JsonPropertyName("countryCode")] public string? CountryCode { get; set; }
    [JsonPropertyName("regionName")] public string? RegionName { get; set; }
    [JsonPropertyName("city")] public string? City { get; set; }
    [JsonPropertyName("zip")] public string? Zip { get; set; }
    [JsonPropertyName("lat")] public double? Lat { get; set; }
    [JsonPropertyName("lon")] public double? Lon { get; set; }
    [JsonPropertyName("timezone")] public string? Timezone { get; set; }
    [JsonPropertyName("isp")] public string? Isp { get; set; }
    [JsonPropertyName("org")] public string? Org { get; set; }
    [JsonPropertyName("as")] public string? As { get; set; }
    [JsonPropertyName("mobile")] public bool? Mobile { get; set; }
    [JsonPropertyName("proxy")] public bool? Proxy { get; set; }
    [JsonPropertyName("hosting")] public bool? Hosting { get; set; }
    [JsonPropertyName("query")] public string? Query { get; set; }
}

/// <summary>
/// 三源并行查询（与 IPService.swift 的 IPChecker 对应）。
/// ipwho.is 用 HTTPS；ip-api.com 免费版只支持 HTTP，HTTPS 会失败，所以必须用 http://。
/// ip-api.com 免费版限流 45 次/分钟，别连续狂点。
/// ipinfo.io 是第三源（HTTPS，免 Key 免费档），只用于多源比对，失败不拖垮其他源。
/// </summary>
public sealed class ApiService
{
    private const string ApiFields =
        "status,message,country,countryCode,regionName,city,zip,lat,lon,timezone,isp,org,as,mobile,proxy,hosting,query";

    private static readonly HttpClient Http = new()
    {
        Timeout = TimeSpan.FromSeconds(15)
    };

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true
    };

    /// <summary>最近一次查询的三源原始数据（多源比对页用，不进历史记录）。</summary>
    public SourceBreakdown? LastSourceBreakdown { get; private set; }

    /// <summary>
    /// 查询指定 IP；传 null 或空字符串时查本机 IP（三个接口都不带 IP 参数）。
    /// </summary>
    public async Task<IPReport> FetchReportAsync(string? ip, CancellationToken ct = default)
    {
        var target = (ip ?? string.Empty).Trim();
        if (target.Length > 0 && !IsValidIP(target))
        {
            throw new ArgumentException("IP 地址格式不正确", nameof(ip));
        }

        var whoUrl = string.IsNullOrEmpty(target)
            ? "https://ipwho.is/"
            : "https://ipwho.is/" + Uri.EscapeDataString(target);
        var apiUrl = string.IsNullOrEmpty(target)
            ? "http://ip-api.com/json/?fields=" + ApiFields
            : "http://ip-api.com/json/" + Uri.EscapeDataString(target) + "?fields=" + ApiFields;
        var infoUrl = string.IsNullOrEmpty(target)
            ? "https://ipinfo.io/json"
            : "https://ipinfo.io/" + Uri.EscapeDataString(target) + "/json";

        // 三个接口并行查，各自失败不拖垮其他源
        var whoTask = FetchJsonAsync<IPWhoResponse>(whoUrl, ct);
        var apiTask = FetchApiWithRetryAsync(apiUrl, ct);
        var infoTask = FetchJsonAsync<IPInfoResponse>(infoUrl, ct);
        await Task.WhenAll(whoTask, apiTask, infoTask).ConfigureAwait(false);

        var who = await whoTask.ConfigureAwait(false);
        var api = await apiTask.ConfigureAwait(false);
        var info = await infoTask.ConfigureAwait(false);

        if (who is null && api is null)
        {
            throw new InvalidOperationException("查询服务没有返回数据");
        }
        if (api is not null && api.Status == "fail")
        {
            throw new InvalidOperationException(string.IsNullOrWhiteSpace(api.Message) ? "查询失败" : api.Message);
        }
        if (who is not null && who.Success == false)
        {
            throw new InvalidOperationException("查询失败");
        }

        // 三源原始数据：比对页并排展示，口径不一致时以既定规则（IsDatacenter）取统一结论
        var infoCoords = info?.Coordinates;
        LastSourceBreakdown = new SourceBreakdown
        {
            Who = new SourceFields
            {
                Country = who?.Country ?? "-",
                Region = who?.Region ?? "-",
                City = who?.City ?? "-",
                Asn = who?.Connection?.Asn is int whoAsn ? "AS" + whoAsn : "-",
                Isp = who?.Connection?.Isp ?? who?.Connection?.Org ?? "-",
                Latitude = who?.Latitude,
                Longitude = who?.Longitude
            },
            Api = new SourceFields
            {
                Country = api?.Country ?? "-",
                Region = api?.RegionName ?? "-",
                City = api?.City ?? "-",
                Asn = api?.As ?? "-",
                Isp = api?.Isp ?? "-",
                Latitude = api?.Lat,
                Longitude = api?.Lon
            },
            Info = new SourceFields
            {
                Country = info?.Country ?? "-",
                Region = info?.Region ?? "-",
                City = info?.City ?? "-",
                Asn = info?.Org ?? "-",
                Isp = info?.Org ?? "-",
                Latitude = infoCoords?.Lat,
                Longitude = infoCoords?.Lon
            }
        };

        var asnText = who?.Connection?.Asn is int asn
            ? "AS" + asn
            : api?.As ?? "-";

        return new IPReport
        {
            Ip = who?.Ip ?? api?.Query ?? info?.Ip ?? (string.IsNullOrEmpty(target) ? "未知" : target),
            Country = who?.Country ?? api?.Country ?? info?.Country ?? "-",
            CountryCode = who?.CountryCode ?? api?.CountryCode ?? info?.Country ?? string.Empty,
            Region = who?.Region ?? api?.RegionName ?? info?.Region ?? "-",
            City = who?.City ?? api?.City ?? info?.City ?? "-",
            Zip = who?.Postal ?? api?.Zip ?? info?.Postal ?? "-",
            Latitude = who?.Latitude ?? api?.Lat ?? infoCoords?.Lat,
            Longitude = who?.Longitude ?? api?.Lon ?? infoCoords?.Lon,
            Timezone = who?.Timezone?.Id ?? api?.Timezone ?? info?.Timezone ?? "-",
            Isp = who?.Connection?.Isp ?? api?.Isp ?? info?.Org ?? "-",
            Org = who?.Connection?.Org ?? api?.Org ?? info?.Org ?? "-",
            Asn = asnText,
            IsProxy = api?.Proxy ?? false,
            IsHosting = api?.Hosting ?? false,
            IsMobile = api?.Mobile ?? false,
            CheckedAt = DateTime.Now
        };
    }

    /// <summary>
    /// ip-api.com 偶发超时/失败时重试一次，避免“不知道”被当成“不是”；
    /// 两次都失败时返回 null，后续按启发式判断，不直接判“不是”。
    /// </summary>
    private static async Task<IPApiResponse?> FetchApiWithRetryAsync(string url, CancellationToken ct)
    {
        var first = await FetchJsonAsync<IPApiResponse>(url, ct).ConfigureAwait(false);
        if (first is not null)
        {
            return first;
        }
        try
        {
            await Task.Delay(TimeSpan.FromSeconds(1), ct).ConfigureAwait(false);
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        return await FetchJsonAsync<IPApiResponse>(url, ct).ConfigureAwait(false);
    }

    private static async Task<T?> FetchJsonAsync<T>(string url, CancellationToken ct) where T : class
    {
        try
        {
            using var response = await Http.GetAsync(url, ct).ConfigureAwait(false);
            if (!response.IsSuccessStatusCode)
            {
                return null;
            }
            var json = await response.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
            return JsonSerializer.Deserialize<T>(json, JsonOptions);
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            // 单个接口失败时返回 null，由其他接口补全；都失败时上层抛错
            return null;
        }
    }

    /// <summary>IP 格式校验（与 iOS 版 IsValidIP 相同规则）。</summary>
    public static bool IsValidIP(string s)
    {
        if (string.IsNullOrWhiteSpace(s))
        {
            return false;
        }
        if (s.Contains(':'))
        {
            // IPv6：只含十六进制、冒号、点、百分号
            if (s.Count(c => c == ':') < 2)
            {
                return false;
            }
            return s.All(c =>
                (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
                || c == ':' || c == '.' || c == '%');
        }
        // IPv4：4 段，每段 0–255
        var parts = s.Split('.');
        if (parts.Length != 4)
        {
            return false;
        }
        foreach (var p in parts)
        {
            if (p.Length == 0 || p.Length > 3)
            {
                return false;
            }
            if (!p.All(char.IsDigit))
            {
                return false;
            }
            if (!int.TryParse(p, out var n) || n > 255)
            {
                return false;
            }
        }
        return true;
    }
}
