using System.Diagnostics;
using System.Net;
using System.Net.Http;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;

namespace IPPurity;

// MARK: - 探测结果（所有网络检测共用，与 NetworkProbes.swift 的 ProbeStatus 对应）
public enum ProbeStatus
{
    Pending,    // 还没测
    Testing,    // 正在测
    Ok,         // 通了
    Restricted, // 服务器回了，但拒绝/拦截了（403/429/5xx）
    Timeout,    // 超时，没回音
    Failed      // 其他错误
}

public static class ProbeStatusExtensions
{
    public static bool IsDone(this ProbeStatus status) => status is not (ProbeStatus.Pending or ProbeStatus.Testing);

    /// <summary>服务器有没有回话（通了或被拦都算“回话了”，只有超时/失败算没回话）。</summary>
    public static bool Responded(this ProbeStatus status) => status is ProbeStatus.Ok or ProbeStatus.Restricted;

    public static string DisplayName(this ProbeStatus status) => status switch
    {
        ProbeStatus.Pending => "待测",
        ProbeStatus.Testing => "检测中…",
        ProbeStatus.Ok => "通畅",
        ProbeStatus.Restricted => "被拦截",
        ProbeStatus.Timeout => "超时",
        ProbeStatus.Failed => "失败",
        _ => "未知"
    };
}

/// <summary>一次 HTTP 探测的结果。</summary>
public sealed class HttpProbeOutcome
{
    public required ProbeStatus Status { get; init; }
    public int? StatusCode { get; init; }
    public int? LatencyMs { get; init; }
    /// <summary>正文里有没有出现人机验证/拦截页的特征词。</summary>
    public bool Challenged { get; init; }
}

/// <summary>
/// 通用网络探测原语（与 NetworkProbes.swift 对应），只用 .NET 8 标准库，不加第三方包。
/// 每一次探测都自带超时，超时返回 Timeout/失败结果，不抛错拖垮调用方。
/// </summary>
public static class NetworkProbes
{
    private const string UserAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36";

    private static readonly HttpClient Http = new();

    /// <summary>人机验证 / 拦截页的特征词（照抄 iOS 版 httpGetProbe）。</summary>
    private static readonly string[] ChallengeKeywords =
    {
        "Attention Required",
        "Just a moment",
        "cf-challenge",
        "Verify you are human",
        "are you a robot"
    };

    private static ProbeStatus StatusForCode(int code) => code switch
    {
        >= 200 and <= 399 => ProbeStatus.Ok,
        401 => ProbeStatus.Ok,
        >= 400 and <= 599 => ProbeStatus.Restricted,
        _ => ProbeStatus.Failed
    };

    // MARK: - HTTP 探测（HEAD：只拿响应头，轻量）
    public static async Task<HttpProbeOutcome> HttpHeadProbeAsync(string url, int timeoutSeconds = 6, CancellationToken ct = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
        var stopwatch = Stopwatch.StartNew();
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Head, url);
            request.Headers.TryAddWithoutValidation("User-Agent", UserAgent);
            request.Headers.TryAddWithoutValidation("Accept", "*/*");
            using var response = await Http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
            stopwatch.Stop();
            return new HttpProbeOutcome
            {
                Status = StatusForCode((int)response.StatusCode),
                StatusCode = (int)response.StatusCode,
                LatencyMs = (int)stopwatch.ElapsedMilliseconds,
                Challenged = false
            };
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Timeout };
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch (HttpRequestException)
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Failed };
        }
        catch
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Failed };
        }
    }

    // MARK: - HTTP 探测（GET Range：只取首字节，轻量；206/200 都算通）
    // 与 iOS build-129 的 httpRangeProbe 一致：不走 HEAD（个别站会把 HEAD 挂起拖慢），
    // 量的是整次 HTTP 请求耗时（含 DNS 与建连），不是纯 TCP 建连。
    public static async Task<HttpProbeOutcome> HttpGetRangeProbeAsync(string url, int timeoutSeconds = 6, CancellationToken ct = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
        var stopwatch = Stopwatch.StartNew();
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, url);
            request.Headers.TryAddWithoutValidation("User-Agent", UserAgent);
            request.Headers.TryAddWithoutValidation("Accept", "*/*");
            request.Headers.TryAddWithoutValidation("Range", "bytes=0-0");
            using var response = await Http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
            // 只读 1 字节就计时，不下完整正文
            try
            {
                var buffer = new byte[1];
                await using var stream = await response.Content.ReadAsStreamAsync(cts.Token).ConfigureAwait(false);
                await stream.ReadAsync(buffer, cts.Token).ConfigureAwait(false);
            }
            catch
            {
                // 正文读不到也不影响状态码判断
            }
            stopwatch.Stop();
            return new HttpProbeOutcome
            {
                Status = StatusForCode((int)response.StatusCode),
                StatusCode = (int)response.StatusCode,
                LatencyMs = (int)stopwatch.ElapsedMilliseconds,
                Challenged = false
            };
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Timeout };
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch (HttpRequestException)
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Failed };
        }
        catch
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Failed };
        }
    }

    // MARK: - HTTP 探测（GET：拿正文前 8KB，判断是不是拦截页）
    public static async Task<HttpProbeOutcome> HttpGetProbeAsync(string url, int timeoutSeconds = 10, CancellationToken ct = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
        var stopwatch = Stopwatch.StartNew();
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, url);
            request.Headers.TryAddWithoutValidation("User-Agent", UserAgent);
            request.Headers.TryAddWithoutValidation("Accept", "text/html,application/xhtml+xml,*/*");
            request.Headers.TryAddWithoutValidation("Accept-Language", "en-US,en;q=0.9");
            using var response = await Http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
            var head = string.Empty;
            try
            {
                // 只读前 8KB 判断拦截页，不下完整正文
                var buffer = new byte[8192];
                await using var stream = await response.Content.ReadAsStreamAsync(cts.Token).ConfigureAwait(false);
                var read = await stream.ReadAsync(buffer, cts.Token).ConfigureAwait(false);
                head = Encoding.UTF8.GetString(buffer, 0, read);
            }
            catch
            {
                // 正文读不到也不影响状态码判断
            }
            stopwatch.Stop();
            var code = (int)response.StatusCode;
            var challenged = code == 403 || ChallengeKeywords.Any(k => head.Contains(k, StringComparison.Ordinal));
            return new HttpProbeOutcome
            {
                Status = StatusForCode(code),
                StatusCode = code,
                LatencyMs = (int)stopwatch.ElapsedMilliseconds,
                Challenged = challenged
            };
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Timeout };
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return new HttpProbeOutcome { Status = ProbeStatus.Failed };
        }
    }

    // MARK: - TCP 端口探测（TcpClient 出站连通性）
    public static async Task<(bool Open, int? LatencyMs)> TcpProbeAsync(string host, int port, int timeoutSeconds = 5, CancellationToken ct = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
        var stopwatch = Stopwatch.StartNew();
        try
        {
            using var client = new TcpClient();
            await client.ConnectAsync(host, port, cts.Token).ConfigureAwait(false);
            stopwatch.Stop();
            return (true, (int)stopwatch.ElapsedMilliseconds);
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            return (false, null);
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return (false, null);
        }
    }

    // MARK: - STUN 探测（RFC 5389 Binding Request，手写，不依赖第三方库）
    /// <summary>
    /// 向 STUN 服务器发一个 Binding Request，返回它看到的本机出口 IP。
    /// 返回 null 表示没收到回应（UDP 不通或超时）。
    /// </summary>
    public static async Task<(string? MappedIP, int? LatencyMs)> StunProbeAsync(string host, int port = 3478, int timeoutSeconds = 5, CancellationToken ct = default)
    {
        // Binding Request：类型 0x0001，长度 0，魔数 0x2112A442 + 12 字节随机事务 ID
        var request = new byte[20];
        request[0] = 0x00; request[1] = 0x01;
        request[2] = 0x00; request[3] = 0x00;
        request[4] = 0x21; request[5] = 0x12; request[6] = 0xA4; request[7] = 0x42;
        Random.Shared.NextBytes(request.AsSpan(8, 12));

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
        var stopwatch = Stopwatch.StartNew();
        try
        {
            using var udp = new UdpClient();
            udp.Connect(host, port);
            await udp.SendAsync(request, cts.Token).ConfigureAwait(false);
            var result = await udp.ReceiveAsync(cts.Token).ConfigureAwait(false);
            stopwatch.Stop();
            return (ParseStunMappedIP(result.Buffer), (int)stopwatch.ElapsedMilliseconds);
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            return (null, null);
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return (null, null);
        }
    }

    /// <summary>解析 STUN 成功响应里的 XOR-MAPPED-ADDRESS（0x0020），拿不到就试 MAPPED-ADDRESS（0x0001）。</summary>
    private static string? ParseStunMappedIP(byte[] data)
    {
        if (data.Length < 20 || data[0] != 0x01 || data[1] != 0x01)
        {
            return null;
        }
        // 魔数（响应头第 4-7 字节）
        byte[] cookieBytes = { 0x21, 0x12, 0xA4, 0x42 };
        var offset = 20;
        while (offset + 4 <= data.Length)
        {
            var type = (data[offset] << 8) | data[offset + 1];
            var length = (data[offset + 2] << 8) | data[offset + 3];
            var valueStart = offset + 4;
            if (valueStart + length > data.Length)
            {
                return null;
            }
            if (type == 0x0020 && length >= 8 && data[valueStart + 1] == 0x01)
            {
                // XOR-MAPPED-ADDRESS：地址与魔数异或
                var bytes = new byte[4];
                for (var i = 0; i < 4; i++)
                {
                    bytes[i] = (byte)(data[valueStart + 4 + i] ^ cookieBytes[i]);
                }
                return string.Join(".", bytes);
            }
            if (type == 0x0001 && length >= 8 && data[valueStart + 1] == 0x01)
            {
                return string.Join(".", data.Skip(valueStart + 4).Take(4));
            }
            // 属性按 4 字节对齐
            offset = valueStart + ((length + 3) / 4 * 4);
        }
        return null;
    }

    // MARK: - DNSBL 查询（Dns.GetHostAddresses 直接解析反查域名，命中返回 127.0.0.x）
    public enum DnsblResult
    {
        Listed,
        Clean,
        Failed
    }

    public static async Task<DnsblResult> DnsblCheckAsync(string ip, string zone, int timeoutSeconds = 6, CancellationToken ct = default)
    {
        if (ip.Split('.').Length != 4)
        {
            return DnsblResult.Failed; // 只支持 IPv4
        }
        var reversed = string.Join(".", ip.Split('.').Reverse());
        var host = $"{reversed}.{zone}";
        try
        {
            var task = Task.Run(() => Dns.GetHostAddresses(host), ct);
            var completed = await Task.WhenAny(task, Task.Delay(TimeSpan.FromSeconds(timeoutSeconds), ct)).ConfigureAwait(false);
            if (completed != task)
            {
                return DnsblResult.Failed; // 超时
            }
            var addresses = await task.ConfigureAwait(false);
            return addresses.Length > 0 ? DnsblResult.Listed : DnsblResult.Clean;
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch (SocketException ex) when (ex.SocketErrorCode == SocketError.HostNotFound)
        {
            return DnsblResult.Clean; // 查无此域名 = 未列入
        }
        catch
        {
            return DnsblResult.Failed;
        }
    }

    // MARK: - 系统解析 vs DoH 解析（DNS 一致性）
    /// <summary>系统解析器解析主机名（example.com 单 IP、稳定，适合做对照）。</summary>
    public static async Task<List<string>> SystemResolveAsync(string host, int timeoutSeconds = 6, CancellationToken ct = default)
    {
        try
        {
            var task = Task.Run(() => Dns.GetHostAddresses(host)
                .Where(a => a.AddressFamily == AddressFamily.InterNetwork)
                .Select(a => a.ToString())
                .ToList(), ct);
            var completed = await Task.WhenAny(task, Task.Delay(TimeSpan.FromSeconds(timeoutSeconds), ct)).ConfigureAwait(false);
            if (completed != task)
            {
                return new List<string>();
            }
            return await task.ConfigureAwait(false);
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return new List<string>();
        }
    }

    /// <summary>DoH 解析主机名，返回解析到的 IP 列表。server: "cloudflare" 或 "google"。</summary>
    public static async Task<List<string>> DohResolveAsync(string host, string server, int timeoutSeconds = 8, CancellationToken ct = default)
    {
        var url = server switch
        {
            "google" => $"https://dns.google/resolve?name={Uri.EscapeDataString(host)}&type=1",
            _ => $"https://cloudflare-dns.com/dns-query?name={Uri.EscapeDataString(host)}&type=A"
        };
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, url);
            request.Headers.TryAddWithoutValidation("Accept", "application/dns-json");
            using var response = await Http.SendAsync(request, cts.Token).ConfigureAwait(false);
            if (!response.IsSuccessStatusCode)
            {
                return new List<string>();
            }
            var json = await response.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(json);
            var result = new List<string>();
            if (doc.RootElement.TryGetProperty("Answer", out var answers))
            {
                foreach (var answer in answers.EnumerateArray())
                {
                    if (answer.TryGetProperty("data", out var data)
                        && data.ValueKind == JsonValueKind.String
                        && data.GetString() is string ip
                        && ip.Split('.').Length == 4)
                    {
                        result.Add(ip);
                    }
                }
            }
            return result;
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return new List<string>();
        }
    }

    // MARK: - Cloudflare trace（官方 cdn-cgi/trace 接口）
    public sealed class CloudflareTrace
    {
        public required string Ip { get; init; }
        public required string Colo { get; init; }
        public string Loc { get; init; } = "-";
        public string Warp { get; init; } = "off";
        public string HttpVersion { get; init; } = "-";
        public string TlsVersion { get; init; } = "-";
        public int? LatencyMs { get; init; }

        /// <summary>节点代码（机场三字码）翻译成城市（照抄 iOS 版对照表）。</summary>
        public string ColoCity => ColoCities.TryGetValue(Colo, out var city) ? city : Colo;

        public static readonly IReadOnlyDictionary<string, string> ColoCities = new Dictionary<string, string>
        {
            ["HKG"] = "香港", ["NRT"] = "东京", ["SIN"] = "新加坡", ["LAX"] = "洛杉矶", ["SJC"] = "圣何塞",
            ["IAD"] = "华盛顿", ["FRA"] = "法兰克福", ["LHR"] = "伦敦", ["SYD"] = "悉尼", ["ICN"] = "首尔",
            ["TPE"] = "台北", ["BKK"] = "曼谷", ["BOM"] = "孟买", ["AMS"] = "阿姆斯特丹", ["CDG"] = "巴黎",
            ["MAD"] = "马德里", ["GRU"] = "圣保罗", ["JNB"] = "约翰内斯堡", ["DXB"] = "迪拜", ["DOH"] = "多哈",
            ["KIX"] = "大阪", ["SEA"] = "西雅图", ["ORD"] = "芝加哥", ["DFW"] = "达拉斯", ["MIA"] = "迈阿密",
            ["YYZ"] = "多伦多", ["MEL"] = "墨尔本", ["AKL"] = "奥克兰", ["DEL"] = "德里", ["CGK"] = "雅加达",
            ["MNL"] = "马尼拉", ["HAN"] = "河内", ["KUL"] = "吉隆坡", ["ZRH"] = "苏黎世", ["VIE"] = "维也纳",
            ["CPH"] = "哥本哈根", ["ARN"] = "斯德哥尔摩", ["OSL"] = "奥斯陆", ["HEL"] = "赫尔辛基", ["DUB"] = "都柏林",
            ["EWR"] = "纽约", ["BOS"] = "波士顿", ["ATL"] = "亚特兰大", ["DEN"] = "丹佛", ["PHX"] = "菲尼克斯",
        };
    }

    public static async Task<CloudflareTrace?> FetchCloudflareTraceAsync(CancellationToken ct = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(10));
        var stopwatch = Stopwatch.StartNew();
        try
        {
            var text = await Http.GetStringAsync("https://www.cloudflare.com/cdn-cgi/trace", cts.Token).ConfigureAwait(false);
            stopwatch.Stop();
            var dict = new Dictionary<string, string>(StringComparer.Ordinal);
            foreach (var line in text.Split('\n'))
            {
                var parts = line.Split('=', 2);
                if (parts.Length == 2)
                {
                    dict[parts[0].Trim()] = parts[1].Trim();
                }
            }
            if (!dict.TryGetValue("ip", out var ip) || !dict.TryGetValue("colo", out var colo))
            {
                return null;
            }
            return new CloudflareTrace
            {
                Ip = ip,
                Colo = colo,
                Loc = dict.TryGetValue("loc", out var loc) ? loc : "-",
                Warp = dict.TryGetValue("warp", out var warp) ? warp : "off",
                HttpVersion = dict.TryGetValue("http", out var http) ? http : "-",
                TlsVersion = dict.TryGetValue("tls", out var tls) ? tls : "-",
                LatencyMs = (int)stopwatch.ElapsedMilliseconds
            };
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return null;
        }
    }

    // MARK: - EDNS 解析器出口（ip-api.com 的公开 EDNS 端点）
    public sealed class EdnsResult
    {
        public required string ResolverIP { get; init; }
        public string ResolverGeo { get; init; } = "-";
    }

    public static async Task<EdnsResult?> FetchEdnsResolverAsync(CancellationToken ct = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(10));
        try
        {
            var json = await Http.GetStringAsync("https://edns.ip-api.com/json", cts.Token).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(json);
            if (!doc.RootElement.TryGetProperty("dns", out var dns))
            {
                return null;
            }
            if (!dns.TryGetProperty("ip", out var ipProp) || ipProp.ValueKind != JsonValueKind.String)
            {
                return null;
            }
            var ip = ipProp.GetString();
            if (string.IsNullOrEmpty(ip))
            {
                return null;
            }
            var geo = dns.TryGetProperty("geo", out var geoProp) && geoProp.ValueKind == JsonValueKind.String
                ? geoProp.GetString() ?? "-"
                : "-";
            return new EdnsResult { ResolverIP = ip, ResolverGeo = geo };
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return null;
        }
    }

    // MARK: - RDAP 注册信息（rdap.org 引导重定向，公开免 Key）
    public sealed class RdapResult
    {
        public string Cidr { get; init; } = "-";
        public string OrgName { get; init; } = "-";
        public string? AbuseEmail { get; init; }
        public string Country { get; init; } = "-";
    }

    public static async Task<RdapResult?> FetchRdapAsync(string ip, CancellationToken ct = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(12));
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, "https://rdap.org/ip/" + Uri.EscapeDataString(ip));
            request.Headers.TryAddWithoutValidation("User-Agent", "IPPurity/2.0");
            request.Headers.TryAddWithoutValidation("Accept", "application/rdap+json");
            using var response = await Http.SendAsync(request, cts.Token).ConfigureAwait(false);
            if (!response.IsSuccessStatusCode)
            {
                return null;
            }
            var json = await response.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;

            var cidr = "-";
            if (root.TryGetProperty("cidr0_cidrs", out var cidrs)
                && cidrs.ValueKind == JsonValueKind.Array
                && cidrs.GetArrayLength() > 0)
            {
                var first = cidrs[0];
                var prefix = first.TryGetProperty("v4prefix", out var v4) ? v4.GetString()
                    : first.TryGetProperty("v6prefix", out var v6) ? v6.GetString()
                    : null;
                var length = first.TryGetProperty("length", out var len) && len.ValueKind == JsonValueKind.Number
                    ? len.GetInt32()
                    : (int?)null;
                if (prefix is not null && length is not null)
                {
                    cidr = $"{prefix}/{length}";
                }
            }

            var org = "-";
            string? abuse = null;
            ScanEntities(root.TryGetProperty("entities", out var entities) ? entities : null, ref org, ref abuse);

            var country = root.TryGetProperty("country", out var countryProp) && countryProp.ValueKind == JsonValueKind.String
                ? countryProp.GetString() ?? "-"
                : "-";
            return new RdapResult { Cidr = cidr, OrgName = org, AbuseEmail = abuse, Country = country };
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch
        {
            return null;
        }
    }

    private static void ScanEntities(JsonElement? entities, ref string org, ref string? abuse)
    {
        if (entities is null || entities.Value.ValueKind != JsonValueKind.Array)
        {
            return;
        }
        foreach (var entity in entities.Value.EnumerateArray())
        {
            var roles = new List<string>();
            if (entity.TryGetProperty("roles", out var rolesProp) && rolesProp.ValueKind == JsonValueKind.Array)
            {
                foreach (var role in rolesProp.EnumerateArray())
                {
                    if (role.ValueKind == JsonValueKind.String)
                    {
                        roles.Add(role.GetString()!);
                    }
                }
            }
            if (entity.TryGetProperty("vcardArray", out var vcard)
                && vcard.ValueKind == JsonValueKind.Array
                && vcard.GetArrayLength() >= 2
                && vcard[1].ValueKind == JsonValueKind.Array)
            {
                foreach (var prop in vcard[1].EnumerateArray())
                {
                    if (prop.ValueKind != JsonValueKind.Array || prop.GetArrayLength() < 4)
                    {
                        continue;
                    }
                    var name = prop[0].ValueKind == JsonValueKind.String ? prop[0].GetString() : null;
                    var value = prop[3].ValueKind == JsonValueKind.String ? prop[3].GetString() : null;
                    if (name is null || value is null)
                    {
                        continue;
                    }
                    if (name == "fn" && org == "-")
                    {
                        org = value;
                    }
                    if (name == "email" && roles.Contains("abuse"))
                    {
                        abuse = value;
                    }
                }
            }
            ScanEntities(entity.TryGetProperty("entities", out var nested) ? nested : null, ref org, ref abuse);
        }
    }
}
