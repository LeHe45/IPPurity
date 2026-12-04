namespace IPPurity;

/// <summary>AI 服务：Claude / GPT（与 DeepModels.swift 的 AIService 对应）。</summary>
public enum AIService
{
    Claude,
    Gpt
}

public static class AIServiceExtensions
{
    public static string DisplayName(this AIService service) => service switch
    {
        AIService.Claude => "Claude",
        AIService.Gpt => "GPT",
        _ => "未知"
    };
}

/// <summary>AI 风险等级：低 / 中 / 高 / 无法评估。</summary>
public enum AIRiskLevel
{
    Low,
    Medium,
    High,
    Unknown // 服务不可达，无法评估
}

public static class AIRiskLevelExtensions
{
    public static string DisplayName(this AIRiskLevel level) => level switch
    {
        AIRiskLevel.Low => "低风险",
        AIRiskLevel.Medium => "中风险",
        AIRiskLevel.High => "高风险",
        AIRiskLevel.Unknown => "无法评估",
        _ => "未知"
    };

    public static System.Drawing.Color Color(this AIRiskLevel level) => level switch
    {
        AIRiskLevel.Low => System.Drawing.Color.FromArgb(0x33, 0xD9, 0x8C),
        AIRiskLevel.Medium => System.Drawing.Color.FromArgb(0xFF, 0xBF, 0x40),
        AIRiskLevel.High => System.Drawing.Color.FromArgb(0xFF, 0x4D, 0x59),
        AIRiskLevel.Unknown => System.Drawing.Color.FromArgb(140, 255, 255, 255),
        _ => System.Drawing.Color.Gray
    };
}

/// <summary>一个 AI 端点的实测结果。</summary>
public sealed class AIEndpointResult
{
    public required string Name { get; init; }
    public required string Url { get; init; }
    public ProbeStatus Status { get; set; } = ProbeStatus.Pending;
    public int? LatencyMs { get; set; }
    public bool Challenged { get; set; }
}

/// <summary>一个 AI 服务的风险评估。</summary>
public sealed class AIRiskAssessment
{
    public required AIService Service { get; init; }
    public required List<AIEndpointResult> Endpoints { get; init; }
    /// <summary>本机评估分（0-100）：由纯度概率推导，不是官方分数；null = 服务不可达，无法评估。</summary>
    public int? Score { get; set; }
    public AIRiskLevel Level { get; set; } = AIRiskLevel.Unknown;
    public string Advice { get; set; } = "服务端点不可达，无法评估，请检查网络后重试。";
}

/// <summary>
/// AI 风险检测：实测各 AI 服务的端点可达性 + 人机验证拦截情况，
/// 再结合本机 IP 的纯度/机房/代理信号，给出我自己的本机评估分。
/// 分数不是 Claude / OpenAI 的官方分数，界面上会写明。
/// 与 AIRiskService.swift 的 AIRiskChecker 对应。
/// </summary>
public sealed class AIRiskChecker
{
    public AIRiskAssessment? Claude { get; private set; }
    public AIRiskAssessment? Gpt { get; private set; }
    public bool IsRunning { get; private set; }

    /// <summary>任何一个端点出结果时触发（在后台线程触发，界面需 Marshal 到 UI 线程）。</summary>
    public event Action? Changed;

    private static List<AIEndpointResult> EndpointsFor(AIService service) => service switch
    {
        AIService.Claude => new List<AIEndpointResult>
        {
            new() { Name = "Claude", Url = "https://claude.ai/" },
            new() { Name = "Anthropic", Url = "https://www.anthropic.com/" },
        },
        AIService.Gpt => new List<AIEndpointResult>
        {
            new() { Name = "ChatGPT", Url = "https://chatgpt.com/" },
            new() { Name = "OpenAI API", Url = "https://api.openai.com/v1/models" },
            new() { Name = "Codex", Url = "https://chatgpt.com/codex" },
            new() { Name = "GitHub Copilot", Url = "https://github.com/" },
        },
        _ => new List<AIEndpointResult>()
    };

    /// <summary>检测一个服务：端点逐个 GET 实测。</summary>
    public async Task RunAsync(AIService service, IPReport? report, CancellationToken ct = default)
    {
        var assessment = new AIRiskAssessment
        {
            Service = service,
            Endpoints = EndpointsFor(service),
            Score = null,
            Level = AIRiskLevel.Unknown,
            Advice = "服务端点不可达，无法评估，请检查网络后重试。"
        };
        SetAssessment(assessment);

        foreach (var endpoint in assessment.Endpoints)
        {
            ct.ThrowIfCancellationRequested();
            endpoint.Status = ProbeStatus.Testing;
            Changed?.Invoke();
            var outcome = await NetworkProbes.HttpGetProbeAsync(endpoint.Url, timeoutSeconds: 10, ct).ConfigureAwait(false);
            endpoint.Status = outcome.Status;
            endpoint.LatencyMs = outcome.LatencyMs;
            endpoint.Challenged = outcome.Challenged;
            Changed?.Invoke();
        }

        // 本机评估分：以纯度概率为底，端点被拦截就封顶，服务全不通就无法评估
        var anyResponded = assessment.Endpoints.Any(e => e.Status.Responded());
        var anyChallenged = assessment.Endpoints.Any(e => e.Challenged);
        if (!anyResponded)
        {
            assessment.Score = null;
            assessment.Level = AIRiskLevel.Unknown;
            assessment.Advice = "服务端点不可达，无法评估，请检查网络后重试。";
        }
        else if (anyChallenged)
        {
            assessment.Score = Math.Min(report?.PurityProbability ?? 25, 25);
            assessment.Level = AIRiskLevel.High;
            assessment.Advice = "服务端点返回了人机验证拦截，当前 IP 访问该服务受限。";
        }
        else if (report is not null)
        {
            var score = report.PurityProbability;
            assessment.Score = score;
            if (score >= 70)
            {
                assessment.Level = AIRiskLevel.Low;
                assessment.Advice = "IP 干净，服务端点通畅，正常使用。";
            }
            else if (score >= 50)
            {
                assessment.Level = AIRiskLevel.Medium;
                assessment.Advice = "有一定风险特征，个别操作可能触发验证。";
            }
            else
            {
                assessment.Level = AIRiskLevel.High;
                assessment.Advice = "风险特征明显，服务可能拦截或要求验证，建议换干净 IP。";
            }
        }
        else
        {
            assessment.Score = null;
            assessment.Level = AIRiskLevel.Unknown;
            assessment.Advice = "服务端点不可达，无法评估，请检查网络后重试。";
        }
        SetAssessment(assessment);
    }

    /// <summary>两个服务一起测。</summary>
    public async Task RunAllAsync(IPReport? report, CancellationToken ct = default)
    {
        if (IsRunning)
        {
            return;
        }
        IsRunning = true;
        try
        {
            await Task.WhenAll(
                RunAsync(AIService.Claude, report, ct),
                RunAsync(AIService.Gpt, report, ct)).ConfigureAwait(false);
        }
        finally
        {
            IsRunning = false;
            Changed?.Invoke();
        }
    }

    private void SetAssessment(AIRiskAssessment assessment)
    {
        if (assessment.Service == AIService.Claude)
        {
            Claude = assessment;
        }
        else
        {
            Gpt = assessment;
        }
        Changed?.Invoke();
    }
}
