namespace IPPurity;

/// <summary>连通性地区分组（与 DeepModels.swift 的 ProbeRegion 对应）。</summary>
public enum ProbeRegion
{
    China,  // 中国
    Japan,  // 日本
    Usa,    // 美国
    Global  // 全球
}

public static class ProbeRegionExtensions
{
    public static string DisplayName(this ProbeRegion region) => region switch
    {
        ProbeRegion.China => "中国",
        ProbeRegion.Japan => "日本",
        ProbeRegion.Usa => "美国",
        ProbeRegion.Global => "全球",
        _ => "未知"
    };

    public static string Flag(this ProbeRegion region) => region switch
    {
        ProbeRegion.China => "🇨🇳",
        ProbeRegion.Japan => "🇯🇵",
        ProbeRegion.Usa => "🇺🇸",
        ProbeRegion.Global => "🌍",
        _ => string.Empty
    };
}

/// <summary>一个待测平台（各平台公开可达的官方首页）。</summary>
public sealed class PlatformProbe
{
    public required string Id { get; init; }        // 域名
    public required string Name { get; init; }      // 显示名
    public required string Url { get; init; }
    public required ProbeRegion Region { get; init; }
    public int?[] Rounds { get; set; } = new int?[3]; // 3 轮延迟（毫秒）；null = 该轮还没跑，-1 = 该轮超时
    public ProbeStatus Status { get; set; } = ProbeStatus.Pending;

    /// <summary>多轮中位数（取已测出且未超时的轮次）。</summary>
    public int? MedianMs
    {
        get
        {
            var done = Rounds.Where(r => r.HasValue && r.Value >= 0).Select(r => r!.Value).OrderBy(x => x).ToArray();
            if (done.Length == 0)
            {
                return null;
            }
            return done[done.Length / 2];
        }
    }

    /// <summary>已跑完的轮数（用于逐个点亮圆点）。</summary>
    public int FinishedRounds => Rounds.Count(r => r.HasValue);

    public bool IsReachable => Status.Responded();
}

/// <summary>全球延迟的一个目标站点。</summary>
public sealed class LatencyTargetResult
{
    public required string Name { get; init; }
    public required string Region { get; init; }
    public required string Url { get; init; }
    public ProbeStatus Status { get; set; } = ProbeStatus.Pending;
    public int? LatencyMs { get; set; }
}

/// <summary>延迟着色分档：≤150ms 快、151–350ms 一般、&gt;350ms 慢。</summary>
public static class LatencyGrade
{
    public static string GradeFor(int ms) => ms switch
    {
        <= 150 => "快",
        <= 350 => "一般",
        _ => "慢"
    };

    public static System.Drawing.Color ColorFor(int ms) => ms switch
    {
        <= 150 => System.Drawing.Color.FromArgb(0x33, 0xD9, 0x8C),
        <= 350 => System.Drawing.Color.FromArgb(0xFF, 0xBF, 0x40),
        _ => System.Drawing.Color.FromArgb(0xFF, 0x4D, 0x59)
    };
}

/// <summary>
/// 连通性选站表（与 DeepModels.swift 的 PlatformCatalog 逐站对应：
/// 中国 12 / 日本 8 / 美国 16 / 全球 8，共 44 站；全球延迟 13 个目标）。
/// 端点均为各站公开首页。
/// </summary>
public static class PlatformCatalog
{
    public const int RoundsPerPlatform = 3;

    public static List<PlatformProbe> All => new()
    {
        // 中国
        new PlatformProbe { Id = "baidu.com", Name = "百度", Url = "https://www.baidu.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "bilibili.com", Name = "哔哩哔哩", Url = "https://www.bilibili.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "douyin.com", Name = "抖音", Url = "https://www.douyin.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "jd.com", Name = "京东", Url = "https://www.jd.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "taobao.com", Name = "淘宝", Url = "https://www.taobao.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "qq.com", Name = "腾讯 QQ", Url = "https://www.qq.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "wechat.com", Name = "微信", Url = "https://wechat.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "zhihu.com", Name = "知乎", Url = "https://www.zhihu.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "weibo.com", Name = "微博", Url = "https://weibo.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "mi.com", Name = "小米", Url = "https://www.mi.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "deepseek.com", Name = "DeepSeek", Url = "https://www.deepseek.com/", Region = ProbeRegion.China },
        new PlatformProbe { Id = "xiaohongshu.com", Name = "小红书", Url = "https://www.xiaohongshu.com/", Region = ProbeRegion.China },
        // 日本
        new PlatformProbe { Id = "yahoo.co.jp", Name = "Yahoo! JP", Url = "https://www.yahoo.co.jp/", Region = ProbeRegion.Japan },
        new PlatformProbe { Id = "line.me", Name = "LINE", Url = "https://line.me/", Region = ProbeRegion.Japan },
        new PlatformProbe { Id = "rakuten.co.jp", Name = "乐天", Url = "https://www.rakuten.co.jp/", Region = ProbeRegion.Japan },
        new PlatformProbe { Id = "nintendo.co.jp", Name = "任天堂", Url = "https://www.nintendo.co.jp/", Region = ProbeRegion.Japan },
        new PlatformProbe { Id = "softbank.jp", Name = "软银", Url = "https://www.softbank.jp/", Region = ProbeRegion.Japan },
        new PlatformProbe { Id = "pixiv.net", Name = "Pixiv", Url = "https://www.pixiv.net/", Region = ProbeRegion.Japan },
        new PlatformProbe { Id = "amazon.co.jp", Name = "亚马逊日本", Url = "https://www.amazon.co.jp/", Region = ProbeRegion.Japan },
        new PlatformProbe { Id = "google.co.jp", Name = "谷歌日本", Url = "https://www.google.co.jp/", Region = ProbeRegion.Japan },
        // 美国
        new PlatformProbe { Id = "apple.com", Name = "Apple", Url = "https://www.apple.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "google.com", Name = "Google", Url = "https://www.google.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "youtube.com", Name = "YouTube", Url = "https://www.youtube.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "github.com", Name = "GitHub", Url = "https://github.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "chatgpt.com", Name = "ChatGPT", Url = "https://chatgpt.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "claude.ai", Name = "Claude", Url = "https://claude.ai/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "grok.com", Name = "Grok", Url = "https://grok.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "instagram.com", Name = "Instagram", Url = "https://www.instagram.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "facebook.com", Name = "Facebook", Url = "https://www.facebook.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "whatsapp.com", Name = "WhatsApp", Url = "https://www.whatsapp.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "discord.com", Name = "Discord", Url = "https://discord.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "x.com", Name = "X", Url = "https://x.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "reddit.com", Name = "Reddit", Url = "https://www.reddit.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "amazon.com", Name = "Amazon", Url = "https://www.amazon.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "netflix.com", Name = "Netflix", Url = "https://www.netflix.com/", Region = ProbeRegion.Usa },
        new PlatformProbe { Id = "microsoft.com", Name = "Microsoft", Url = "https://www.microsoft.com/", Region = ProbeRegion.Usa },
        // 全球
        new PlatformProbe { Id = "cloudflare.com", Name = "Cloudflare", Url = "https://www.cloudflare.com/", Region = ProbeRegion.Global },
        new PlatformProbe { Id = "wikipedia.org", Name = "Wikipedia", Url = "https://www.wikipedia.org/", Region = ProbeRegion.Global },
        new PlatformProbe { Id = "open.spotify.com", Name = "Spotify", Url = "https://open.spotify.com/", Region = ProbeRegion.Global },
        new PlatformProbe { Id = "telegram.org", Name = "Telegram", Url = "https://telegram.org/", Region = ProbeRegion.Global },
        new PlatformProbe { Id = "tiktok.com", Name = "TikTok", Url = "https://www.tiktok.com/", Region = ProbeRegion.Global },
        new PlatformProbe { Id = "npmjs.com", Name = "npm", Url = "https://www.npmjs.com/", Region = ProbeRegion.Global },
        new PlatformProbe { Id = "cdn.jsdelivr.net", Name = "jsDelivr", Url = "https://cdn.jsdelivr.net/", Region = ProbeRegion.Global },
        new PlatformProbe { Id = "deepl.com", Name = "DeepL", Url = "https://www.deepl.com/", Region = ProbeRegion.Global },
    };

    /// <summary>全球延迟：本机到各区域代表站点的延迟。</summary>
    public static List<LatencyTargetResult> LatencyTargets => new()
    {
        new LatencyTargetResult { Name = "百度", Region = "中国", Url = "https://www.baidu.com/" },
        new LatencyTargetResult { Name = "谷歌日本", Region = "日本", Url = "https://www.google.co.jp/" },
        new LatencyTargetResult { Name = "亚马逊日本", Region = "日本", Url = "https://www.amazon.co.jp/" },
        new LatencyTargetResult { Name = "谷歌新加坡", Region = "新加坡", Url = "https://www.google.com.sg/" },
        new LatencyTargetResult { Name = "Cloudflare", Region = "全球", Url = "https://www.cloudflare.com/" },
        new LatencyTargetResult { Name = "GitHub", Region = "美国", Url = "https://github.com/" },
        new LatencyTargetResult { Name = "谷歌美国", Region = "美国", Url = "https://www.google.com/" },
        new LatencyTargetResult { Name = "亚马逊美国", Region = "美国", Url = "https://www.amazon.com/" },
        new LatencyTargetResult { Name = "微软", Region = "美国", Url = "https://www.microsoft.com/" },
        new LatencyTargetResult { Name = "苹果", Region = "美国", Url = "https://www.apple.com/" },
        new LatencyTargetResult { Name = "亚马逊德国", Region = "德国", Url = "https://www.amazon.de/" },
        new LatencyTargetResult { Name = "谷歌英国", Region = "英国", Url = "https://www.google.co.uk/" },
        new LatencyTargetResult { Name = "亚马逊澳洲", Region = "澳大利亚", Url = "https://www.amazon.com.au/" },
    };
}

/// <summary>
/// 连通性检测器：按地区分组，每平台 3 轮 HEAD 探测，逐轮出结果、实时更新。
/// 与 ConnectivityService.swift 的 ConnectivityChecker 对应。
/// 每出一个结果就触发 Changed 事件，界面据此刷新分组可达数与平均延迟。
/// </summary>
public sealed class ConnectivityChecker
{
    private const int BatchSize = 8;

    public List<PlatformProbe> Platforms { get; } = PlatformCatalog.All;
    public List<LatencyTargetResult> LatencyTargets { get; } = PlatformCatalog.LatencyTargets;
    public bool IsRunning { get; private set; }
    public bool IsLatencyRunning { get; private set; }
    public bool Started { get; private set; }

    /// <summary>任何一站/一轮出结果时触发（在后台线程触发，界面需 Marshal 到 UI 线程）。</summary>
    public event Action? Changed;

    // MARK: - 分组统计（实时算：每出一个结果就变）
    public IEnumerable<PlatformProbe> PlatformsIn(ProbeRegion region) =>
        Platforms.Where(p => p.Region == region);

    /// <summary>某组：可达数 / 总数 / 平均延迟（只算已测完且可达的）。</summary>
    public (int Reachable, int Total, int? AvgMs) StatsFor(ProbeRegion region)
    {
        var group = PlatformsIn(region).ToList();
        var done = group.Where(p => p.Status.IsDone()).ToList();
        var reachable = done.Where(p => p.IsReachable).ToList();
        var latencies = reachable.Select(p => p.MedianMs).Where(m => m.HasValue).Select(m => m!.Value).ToList();
        int? avg = latencies.Count == 0 ? null : latencies.Sum() / latencies.Count;
        return (reachable.Count, group.Count, avg);
    }

    public int TotalReachable => Platforms.Count(p => p.Status.IsDone() && p.IsReachable);
    public int TotalCount => Platforms.Count;

    // MARK: - 全部重测
    public async Task RunAllAsync(CancellationToken ct = default)
    {
        if (IsRunning)
        {
            return;
        }
        IsRunning = true;
        Started = true;
        try
        {
            ResetAll();
            await RunAsync(Platforms, ct).ConfigureAwait(false);
        }
        finally
        {
            IsRunning = false;
            Changed?.Invoke();
        }
    }

    /// <summary>只重测一个地区。</summary>
    public async Task RunRegionAsync(ProbeRegion region, CancellationToken ct = default)
    {
        if (IsRunning)
        {
            return;
        }
        IsRunning = true;
        Started = true;
        try
        {
            foreach (var p in Platforms.Where(p => p.Region == region))
            {
                p.Rounds = new int?[PlatformCatalog.RoundsPerPlatform];
                p.Status = ProbeStatus.Pending;
            }
            Changed?.Invoke();
            await RunAsync(Platforms.Where(p => p.Region == region).ToList(), ct).ConfigureAwait(false);
        }
        finally
        {
            IsRunning = false;
            Changed?.Invoke();
        }
    }

    private void ResetAll()
    {
        foreach (var p in Platforms)
        {
            p.Rounds = new int?[PlatformCatalog.RoundsPerPlatform];
            p.Status = ProbeStatus.Pending;
        }
        Changed?.Invoke();
    }

    /// <summary>分批并发测：每批 8 个平台同时跑，每平台 3 轮顺序跑，出一轮就更新一行。</summary>
    private async Task RunAsync(List<PlatformProbe> targets, CancellationToken ct)
    {
        var index = 0;
        while (index < targets.Count)
        {
            ct.ThrowIfCancellationRequested();
            var batch = targets.Skip(index).Take(BatchSize).ToList();
            await Task.WhenAll(batch.Select(p => ProbePlatformAsync(p, ct))).ConfigureAwait(false);
            index += BatchSize;
        }
    }

    private async Task ProbePlatformAsync(PlatformProbe target, CancellationToken ct)
    {
        target.Status = ProbeStatus.Testing;
        Changed?.Invoke();
        var sawResponse = false;
        var sawRestricted = false;
        for (var round = 0; round < PlatformCatalog.RoundsPerPlatform; round++)
        {
            ct.ThrowIfCancellationRequested();
            var outcome = await NetworkProbes.HttpHeadProbeAsync(target.Url, timeoutSeconds: 6, ct).ConfigureAwait(false);
            if (outcome.Status.Responded())
            {
                sawResponse = true;
                if (outcome.Status == ProbeStatus.Restricted)
                {
                    sawRestricted = true;
                }
                target.Rounds[round] = outcome.LatencyMs ?? -1;
            }
            else
            {
                target.Rounds[round] = -1;
            }
            Changed?.Invoke();
            // 每轮之间歇一小下，让圆点逐个亮起的效果看得见
            if (round < PlatformCatalog.RoundsPerPlatform - 1)
            {
                try
                {
                    await Task.Delay(TimeSpan.FromMilliseconds(120), ct).ConfigureAwait(false);
                }
                catch (OperationCanceledException)
                {
                    throw;
                }
            }
        }
        target.Status = !sawResponse
            ? ProbeStatus.Timeout
            : sawRestricted ? ProbeStatus.Restricted : ProbeStatus.Ok;
        Changed?.Invoke();
    }

    // MARK: - 全球延迟（本机到各区域代表站点的延迟，1 轮）
    public async Task RunLatencyAsync(CancellationToken ct = default)
    {
        if (IsLatencyRunning)
        {
            return;
        }
        IsLatencyRunning = true;
        try
        {
            foreach (var t in LatencyTargets)
            {
                t.Status = ProbeStatus.Pending;
                t.LatencyMs = null;
            }
            Changed?.Invoke();
            await Task.WhenAll(LatencyTargets.Select(t => ProbeLatencyTargetAsync(t, ct))).ConfigureAwait(false);
        }
        finally
        {
            IsLatencyRunning = false;
            Changed?.Invoke();
        }
    }

    private async Task ProbeLatencyTargetAsync(LatencyTargetResult target, CancellationToken ct)
    {
        target.Status = ProbeStatus.Testing;
        Changed?.Invoke();
        // 全球延迟：每站 3 轮 GET Range 取最快（与 iOS build-129 一致），超时 6 秒；
        // 每轮出数就地更新，不用等 3 轮跑完。量的是整次 HTTP 请求耗时（含 DNS 与建连）。
        int? best = null;
        var sawRestricted = false;
        var sawFailed = false;
        for (var round = 0; round < 3; round++)
        {
            ct.ThrowIfCancellationRequested();
            var outcome = await NetworkProbes.HttpGetRangeProbeAsync(target.Url, timeoutSeconds: 6, ct).ConfigureAwait(false);
            if (outcome.Status.Responded())
            {
                if (outcome.Status == ProbeStatus.Restricted)
                {
                    sawRestricted = true;
                }
                if (outcome.LatencyMs.HasValue)
                {
                    best = best.HasValue ? Math.Min(best.Value, outcome.LatencyMs.Value) : outcome.LatencyMs.Value;
                    target.LatencyMs = best;
                }
                target.Status = outcome.Status;
            }
            else if (outcome.Status == ProbeStatus.Failed)
            {
                sawFailed = true;
            }
            Changed?.Invoke();
            if (round < 2)
            {
                try
                {
                    await Task.Delay(TimeSpan.FromMilliseconds(100), ct).ConfigureAwait(false);
                }
                catch (OperationCanceledException)
                {
                    throw;
                }
            }
        }
        target.Status = best.HasValue
            ? sawRestricted ? ProbeStatus.Restricted : ProbeStatus.Ok
            : sawFailed ? ProbeStatus.Failed : ProbeStatus.Timeout;
        Changed?.Invoke();
    }
}
