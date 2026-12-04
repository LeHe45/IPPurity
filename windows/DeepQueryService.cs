using System.Net;
using System.Net.NetworkInformation;

namespace IPPurity;

/// <summary>多源比对的一行：字段名 + 三个源各自的值。</summary>
public sealed class CompareRow
{
    public required string Field { get; init; }
    public required string WhoValue { get; init; }
    public required string ApiValue { get; init; }
    public required string InfoValue { get; init; }

    /// <summary>三个源是否一致（"-" 或空不计入）。</summary>
    public bool Match
    {
        get
        {
            var values = new[] { WhoValue, ApiValue, InfoValue }
                .Where(v => v != "-" && !string.IsNullOrEmpty(v)).ToList();
            if (values.Count == 0)
            {
                return true;
            }
            var first = values[0];
            return values.All(v => v == first);
        }
    }
}

/// <summary>端口探测结果（出站连通性）。</summary>
public sealed class PortResult
{
    public required string Host { get; init; }
    public required int Port { get; init; }
    public required string Label { get; init; }
    public ProbeStatus Status { get; set; } = ProbeStatus.Pending;
    public int? LatencyMs { get; set; }
}

/// <summary>DNSBL 黑名单结果。</summary>
public sealed class DnsblCheckResult
{
    public required string Zone { get; init; }
    public required string Label { get; init; }
    public NetworkProbes.DnsblResult Result { get; set; } = NetworkProbes.DnsblResult.Failed;
}

/// <summary>STUN 探测结果。</summary>
public sealed class StunCheckResult
{
    public required string Server { get; init; }
    public string? MappedIP { get; set; }
    public int? LatencyMs { get; set; }
    public ProbeStatus Status { get; set; } = ProbeStatus.Pending;
}

/// <summary>人机流量启发式判断（我自己的规则，界面上会写明是启发式）。</summary>
public enum TrafficKind
{
    Human,   // 人类流量特征
    Machine, // 机器流量特征
    Mixed    // 混合流量特征
}

public static class TrafficKindExtensions
{
    public static string DisplayName(this TrafficKind kind) => kind switch
    {
        TrafficKind.Human => "人类流量特征",
        TrafficKind.Machine => "机器流量特征",
        TrafficKind.Mixed => "混合流量特征",
        _ => "未知"
    };
}

public enum StunVerdict
{
    NotRun,
    Consistent,  // UDP 出口与 TCP 出口一致
    Mismatch,    // UDP 走了不同出口
    Unreachable  // UDP 不通，无法判断
}

public enum DnsLeakVerdict
{
    NotRun,
    Match,     // 解析器与出口同地区，未见泄露
    Mismatch,  // 解析器与出口不同地区，可能泄露或分流
    Unknown    // 查不到，无法判断
}

/// <summary>
/// 深度查询：多源比对、端口、黑名单、DNS 泄露、STUN、Cloudflare、RDAP、人机流量。
/// 每一项都是本机实测或公开免费接口返回的真实数据；做不出的显示“暂不支持”，不编数。
/// 与 DeepQueryService.swift 的 DeepQueryChecker 对应。
/// </summary>
public sealed class DeepQueryChecker
{
    public List<CompareRow> Comparison { get; private set; } = new();
    public List<PortResult> Ports { get; } = DefaultPorts();
    public List<DnsblCheckResult> Dnsbl { get; } = DefaultDnsbl();
    public bool DnsblChecked { get; private set; }
    public string? ResolverIP { get; private set; }
    public string? ResolverGeo { get; private set; }
    public bool? DnsConsistent { get; private set; }
    public bool DnsChecked { get; private set; }
    public List<StunCheckResult> StunResults { get; } = new()
    {
        new StunCheckResult { Server = "stun.l.google.com" },
        new StunCheckResult { Server = "stun.cloudflare.com" },
    };
    public StunVerdict StunVerdict { get; private set; } = StunVerdict.NotRun;
    public NetworkProbes.CloudflareTrace? Cloudflare { get; private set; }
    public bool CloudflareChecked { get; private set; }
    public NetworkProbes.RdapResult? Rdap { get; private set; }
    public bool RdapChecked { get; private set; }
    public bool VpnActive { get; private set; }
    public bool ProxyOn { get; private set; }
    public TrafficKind? Traffic { get; private set; }
    public bool IsRunning { get; private set; }

    /// <summary>任何一项出结果时触发（在后台线程触发，界面需 Marshal 到 UI 线程）。</summary>
    public event Action? Changed;

    /// <summary>出站端口探测表（我自己的选端口：常用服务端口）。</summary>
    private static List<PortResult> DefaultPorts() => new()
    {
        new PortResult { Host = "8.8.8.8", Port = 53, Label = "DNS" },
        new PortResult { Host = "8.8.8.8", Port = 443, Label = "HTTPS" },
        new PortResult { Host = "8.8.8.8", Port = 80, Label = "HTTP" },
        new PortResult { Host = "1.1.1.1", Port = 443, Label = "HTTPS" },
        new PortResult { Host = "1.1.1.1", Port = 53, Label = "DNS" },
        new PortResult { Host = "8.8.8.8", Port = 22, Label = "SSH" },
        new PortResult { Host = "8.8.8.8", Port = 25, Label = "SMTP" },
        new PortResult { Host = "8.8.8.8", Port = 587, Label = "SMTP 提交" },
        new PortResult { Host = "8.8.8.8", Port = 465, Label = "SMTPS" },
        new PortResult { Host = "8.8.8.8", Port = 993, Label = "IMAPS" },
        new PortResult { Host = "8.8.8.8", Port = 995, Label = "POP3S" },
        new PortResult { Host = "8.8.8.8", Port = 143, Label = "IMAP" },
        new PortResult { Host = "8.8.8.8", Port = 110, Label = "POP3" },
        new PortResult { Host = "8.8.8.8", Port = 21, Label = "FTP" },
        new PortResult { Host = "8.8.8.8", Port = 3306, Label = "MySQL" },
        new PortResult { Host = "8.8.8.8", Port = 3389, Label = "RDP" },
        new PortResult { Host = "8.8.8.8", Port = 8080, Label = "HTTP 备用" },
        new PortResult { Host = "8.8.8.8", Port = 8443, Label = "HTTPS 备用" },
    };

    /// <summary>DNSBL 黑名单表（公开免费的 DNSBL，不用 Key）。</summary>
    private static List<DnsblCheckResult> DefaultDnsbl() => new()
    {
        new DnsblCheckResult { Zone = "zen.spamhaus.org", Label = "Spamhaus ZEN" },
        new DnsblCheckResult { Zone = "bl.spamcop.net", Label = "SpamCop" },
        new DnsblCheckResult { Zone = "cbl.abuseat.org", Label = "Abuseat CBL" },
        new DnsblCheckResult { Zone = "dnsbl.dronebl.org", Label = "DroneBL" },
    };

    // MARK: - 多源比对（三个源的原始字段并排展示）
    public void BuildComparison(SourceBreakdown? breakdown)
    {
        if (breakdown is null)
        {
            Comparison = new List<CompareRow>();
            return;
        }
        static string Coord(double? lat, double? lon) =>
            lat.HasValue && lon.HasValue ? $"{lat.Value:F2}, {lon.Value:F2}" : "-";
        Comparison = new List<CompareRow>
        {
            new() { Field = "国家", WhoValue = breakdown.Who.Country, ApiValue = breakdown.Api.Country, InfoValue = breakdown.Info.Country },
            new() { Field = "地区", WhoValue = breakdown.Who.Region, ApiValue = breakdown.Api.Region, InfoValue = breakdown.Info.Region },
            new() { Field = "城市", WhoValue = breakdown.Who.City, ApiValue = breakdown.Api.City, InfoValue = breakdown.Info.City },
            new() { Field = "ASN", WhoValue = breakdown.Who.Asn, ApiValue = breakdown.Api.Asn, InfoValue = breakdown.Info.Asn },
            new() { Field = "运营商", WhoValue = breakdown.Who.Isp, ApiValue = breakdown.Api.Isp, InfoValue = breakdown.Info.Isp },
            new() { Field = "经纬度", WhoValue = Coord(breakdown.Who.Latitude, breakdown.Who.Longitude), ApiValue = Coord(breakdown.Api.Latitude, breakdown.Api.Longitude), InfoValue = Coord(breakdown.Info.Latitude, breakdown.Info.Longitude) },
        };
        Changed?.Invoke();
    }

    // MARK: - 人机流量启发式（我自己的规则，界面上写明是启发式）
    public void BuildTraffic(IPReport? report)
    {
        if (report is null)
        {
            Traffic = null;
            return;
        }
        Traffic = report.IsProxy || report.IsHosting
            ? TrafficKind.Machine
            : report.IsMobile ? TrafficKind.Mixed : TrafficKind.Human;
        Changed?.Invoke();
    }

    // MARK: - 全部检测
    public async Task RunAllAsync(IPReport? report, SourceBreakdown? breakdown, CancellationToken ct = default)
    {
        if (IsRunning)
        {
            return;
        }
        IsRunning = true;
        try
        {
            BuildComparison(breakdown);
            BuildTraffic(report);
            VpnActive = VpnInterfaceActive();
            ProxyOn = ProxyConfigured();
            Changed?.Invoke();
            await Task.WhenAll(
                RunPortsAsync(ct),
                RunDnsblAsync(report?.Ip, ct),
                RunDnsLeakAsync(ct),
                RunStunAsync(report?.Ip, ct),
                RunCloudflareAsync(ct),
                RunRdapAsync(report?.Ip, ct)).ConfigureAwait(false);
        }
        finally
        {
            IsRunning = false;
            Changed?.Invoke();
        }
    }

    // MARK: - 端口
    public async Task RunPortsAsync(CancellationToken ct = default)
    {
        foreach (var p in Ports)
        {
            p.Status = ProbeStatus.Pending;
            p.LatencyMs = null;
        }
        Changed?.Invoke();
        await Task.WhenAll(Ports.Select(p => ProbePortAsync(p, ct))).ConfigureAwait(false);
    }

    private async Task ProbePortAsync(PortResult target, CancellationToken ct)
    {
        target.Status = ProbeStatus.Testing;
        Changed?.Invoke();
        var (open, ms) = await NetworkProbes.TcpProbeAsync(target.Host, target.Port, timeoutSeconds: 5, ct).ConfigureAwait(false);
        target.Status = open ? ProbeStatus.Ok : ProbeStatus.Timeout;
        target.LatencyMs = ms;
        Changed?.Invoke();
    }

    // MARK: - 黑名单
    public async Task RunDnsblAsync(string? ip, CancellationToken ct = default)
    {
        DnsblChecked = false;
        foreach (var d in Dnsbl)
        {
            d.Result = NetworkProbes.DnsblResult.Failed;
        }
        Changed?.Invoke();
        if (string.IsNullOrEmpty(ip))
        {
            return;
        }
        await Task.WhenAll(Dnsbl.Select(d => ProbeDnsblAsync(d, ip, ct))).ConfigureAwait(false);
        DnsblChecked = true;
        Changed?.Invoke();
    }

    private async Task ProbeDnsblAsync(DnsblCheckResult target, string ip, CancellationToken ct)
    {
        target.Result = await NetworkProbes.DnsblCheckAsync(ip, target.Zone, timeoutSeconds: 6, ct).ConfigureAwait(false);
        Changed?.Invoke();
    }

    // MARK: - DNS 泄露：EDNS 解析器出口 + 系统/DoH 一致性
    public async Task RunDnsLeakAsync(CancellationToken ct = default)
    {
        DnsChecked = false;
        ResolverIP = null;
        ResolverGeo = null;
        DnsConsistent = null;
        Changed?.Invoke();
        var edns = await NetworkProbes.FetchEdnsResolverAsync(ct).ConfigureAwait(false);
        if (edns is not null)
        {
            ResolverIP = edns.ResolverIP;
            ResolverGeo = edns.ResolverGeo;
        }
        // 对照：系统解析与 DoH 解析 example.com（单 IP，稳定）是否一致
        var sysIPs = new HashSet<string>(await NetworkProbes.SystemResolveAsync("example.com", timeoutSeconds: 6, ct).ConfigureAwait(false));
        var dohIPs = new HashSet<string>(await NetworkProbes.DohResolveAsync("example.com", "cloudflare", timeoutSeconds: 8, ct).ConfigureAwait(false));
        if (sysIPs.Count > 0 && dohIPs.Count > 0)
        {
            DnsConsistent = sysIPs.Overlaps(dohIPs);
        }
        else
        {
            DnsConsistent = null;
        }
        DnsChecked = true;
        Changed?.Invoke();
    }

    /// <summary>DNS 泄露结论：解析器地区与出口地区是否一致（我自己的判断规则）。</summary>
    public DnsLeakVerdict DnsLeakVerdict(string? egressCountry)
    {
        if (!DnsChecked)
        {
            return DnsLeakVerdict.NotRun;
        }
        if (ResolverGeo is null || egressCountry is null)
        {
            return DnsLeakVerdict.Unknown;
        }
        // 解析器地理描述里含不含出口国家名
        if (ResolverGeo.Contains(egressCountry, StringComparison.OrdinalIgnoreCase)
            || egressCountry.Contains(ResolverGeo, StringComparison.OrdinalIgnoreCase))
        {
            return DnsLeakVerdict.Match;
        }
        return DnsLeakVerdict.Mismatch;
    }

    // MARK: - STUN / WebRTC UDP 出口
    public async Task RunStunAsync(string? egressIP, CancellationToken ct = default)
    {
        StunVerdict = StunVerdict.NotRun;
        foreach (var s in StunResults)
        {
            s.Status = ProbeStatus.Pending;
            s.MappedIP = null;
            s.LatencyMs = null;
        }
        Changed?.Invoke();
        await Task.WhenAll(StunResults.Select(s => ProbeStunAsync(s, ct))).ConfigureAwait(false);
        var mapped = StunResults.Where(s => s.MappedIP is not null).Select(s => s.MappedIP!).ToList();
        if (mapped.Count == 0)
        {
            StunVerdict = StunVerdict.Unreachable;
        }
        else if (!string.IsNullOrEmpty(egressIP) && mapped.All(m => m == egressIP))
        {
            StunVerdict = StunVerdict.Consistent;
        }
        else if (!string.IsNullOrEmpty(egressIP))
        {
            StunVerdict = StunVerdict.Mismatch;
        }
        else
        {
            StunVerdict = StunVerdict.Unreachable;
        }
        Changed?.Invoke();
    }

    private async Task ProbeStunAsync(StunCheckResult target, CancellationToken ct)
    {
        target.Status = ProbeStatus.Testing;
        Changed?.Invoke();
        var (ip, ms) = await NetworkProbes.StunProbeAsync(target.Server, timeoutSeconds: 5, ct).ConfigureAwait(false);
        target.MappedIP = ip;
        target.LatencyMs = ms;
        target.Status = ip is null ? ProbeStatus.Timeout : ProbeStatus.Ok;
        Changed?.Invoke();
    }

    // MARK: - Cloudflare
    public async Task RunCloudflareAsync(CancellationToken ct = default)
    {
        CloudflareChecked = false;
        Changed?.Invoke();
        Cloudflare = await NetworkProbes.FetchCloudflareTraceAsync(ct).ConfigureAwait(false);
        CloudflareChecked = true;
        Changed?.Invoke();
    }

    // MARK: - RDAP
    public async Task RunRdapAsync(string? ip, CancellationToken ct = default)
    {
        RdapChecked = false;
        Rdap = null;
        Changed?.Invoke();
        if (!string.IsNullOrEmpty(ip))
        {
            Rdap = await NetworkProbes.FetchRdapAsync(ip, ct).ConfigureAwait(false);
        }
        RdapChecked = true;
        Changed?.Invoke();
    }

    // MARK: - VPN / 代理配置检测（本机接口与系统代理设置，Windows 实现）
    /// <summary>
    /// 是否有 VPN 隧道接口：网卡名/描述里出现 VPN、TAP、WireGuard、OpenVPN、PPP 等字样且已启用。
    /// 桌面 Windows 没有 iOS 的 utun 接口，改用网卡名启发式判断。
    /// </summary>
    public static bool VpnInterfaceActive()
    {
        try
        {
            string[] keywords = { "vpn", "tap-", "tap ", "wireguard", "openvpn", "ppp", "pptp", "l2tp", "sstp", "ikev2", "tunnel", "nordlynx", "zerotier", "tailscale" };
            foreach (var nic in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (nic.OperationalStatus != OperationalStatus.Up)
                {
                    continue;
                }
                var text = $"{nic.Name} {nic.Description}".ToLowerInvariant();
                if (keywords.Any(k => text.Contains(k, StringComparison.Ordinal)))
                {
                    return true;
                }
            }
            return false;
        }
        catch
        {
            return false;
        }
    }

    /// <summary>
    /// 系统代理设置里是否配了代理：用系统代理去解析一个外部地址，
    /// 返回的代理地址不是目标本身就说明配了代理。
    /// </summary>
    public static bool ProxyConfigured()
    {
        try
        {
            var proxy = WebRequest.GetSystemWebProxy();
            var target = new Uri("http://example.com/");
            if (proxy.IsBypassed(target))
            {
                return false;
            }
            var proxyUri = proxy.GetProxy(target);
            return proxyUri is not null && proxyUri.Host != target.Host;
        }
        catch
        {
            return false;
        }
    }
}
