import Foundation

/// AI 风险检测：实测各 AI 服务的端点可达性 + 人机验证拦截情况，
/// 再结合本机 IP 的纯度/机房/代理信号，给出我自己的本机评估分。
/// 分数不是 Claude / OpenAI 的官方分数，界面上会写明。
@MainActor
final class AIRiskChecker: ObservableObject {
    @Published var claude: AIRiskAssessment?
    @Published var gpt: AIRiskAssessment?
    @Published var isRunning = false

    private func endpoints(for service: AIService) -> [AIEndpointResult] {
        switch service {
        case .claude:
            return [
                AIEndpointResult(name: "Claude", url: "https://claude.ai/"),
                AIEndpointResult(name: "Anthropic", url: "https://www.anthropic.com/"),
            ]
        case .gpt:
            return [
                AIEndpointResult(name: "ChatGPT", url: "https://chatgpt.com/"),
                AIEndpointResult(name: "OpenAI API", url: "https://api.openai.com/v1/models"),
                AIEndpointResult(name: "Codex", url: "https://chatgpt.com/codex"),
                AIEndpointResult(name: "GitHub Copilot", url: "https://github.com/"),
            ]
        }
    }

    /// 检测一个服务：端点逐个 GET 实测
    func run(service: AIService, report: IPReport?) async {
        var assessment = AIRiskAssessment(
            service: service,
            endpoints: endpoints(for: service),
            score: nil,
            level: .unknown,
            adviceKey: "ai.advice.unknown"
        )
        switch service {
        case .claude: claude = assessment
        case .gpt: gpt = assessment
        }

        for i in assessment.endpoints.indices {
            assessment.endpoints[i].status = .testing
            switch service {
            case .claude: claude = assessment
            case .gpt: gpt = assessment
            }
            guard let url = URL(string: assessment.endpoints[i].url) else {
                assessment.endpoints[i].status = .failed
                continue
            }
            let outcome = await httpGetProbe(url: url, timeout: 10)
            assessment.endpoints[i].status = outcome.status
            assessment.endpoints[i].latencyMs = outcome.latencyMs
            assessment.endpoints[i].challenged = outcome.challenged
            switch service {
            case .claude: claude = assessment
            case .gpt: gpt = assessment
            }
        }

        // 本机评估分：以纯度概率为底，端点被拦截就封顶，服务全不通就无法评估
        let anyResponded = assessment.endpoints.contains { $0.status.responded }
        let anyChallenged = assessment.endpoints.contains { $0.challenged }
        if !anyResponded {
            assessment.score = nil
            assessment.level = .unknown
            assessment.adviceKey = "ai.advice.unknown"
        } else if anyChallenged {
            assessment.score = min(report?.purityProbability ?? 25, 25)
            assessment.level = .high
            assessment.adviceKey = "ai.advice.blocked"
        } else if let report = report {
            let score = report.purityProbability
            assessment.score = score
            if score >= 70 {
                assessment.level = .low
                assessment.adviceKey = "ai.advice.low"
            } else if score >= 50 {
                assessment.level = .medium
                assessment.adviceKey = "ai.advice.medium"
            } else {
                assessment.level = .high
                assessment.adviceKey = "ai.advice.high"
            }
        } else {
            assessment.score = nil
            assessment.level = .unknown
            assessment.adviceKey = "ai.advice.unknown"
        }
        switch service {
        case .claude: claude = assessment
        case .gpt: gpt = assessment
        }
    }

    /// 两个服务一起测
    func runAll(report: IPReport?) async {
        guard !isRunning else { return }
        isRunning = true
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.run(service: .claude, report: report) }
            group.addTask { await self.run(service: .gpt, report: report) }
        }
        isRunning = false
    }
}
