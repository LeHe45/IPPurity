import Foundation

/// 连通性检测器：按地区分组，每平台 3 轮 HEAD 探测，逐轮出结果、实时更新
@MainActor
final class ConnectivityChecker: ObservableObject {
    @Published var platforms: [PlatformProbe] = PlatformCatalog.all
    @Published var latencyTargets: [LatencyTargetResult] = PlatformCatalog.latencyTargets.map {
        LatencyTargetResult(name: $0.name, region: $0.region, url: $0.url)
    }
    @Published var isRunning = false
    @Published var isLatencyRunning = false
    @Published var started = false

    private let batchSize = 8

    // MARK: - 分组统计（实时算：每出一个结果就变）
    func platforms(in region: ProbeRegion) -> [PlatformProbe] {
        platforms.filter { $0.region == region }
    }

    /// 某组：可达数 / 总数 / 平均延迟（只算已测完且可达的）
    func stats(for region: ProbeRegion) -> (reachable: Int, total: Int, avgMs: Int?) {
        let group = platforms(in: region)
        let done = group.filter { $0.status.isDone }
        let reachable = done.filter { $0.isReachable }
        let latencies = reachable.compactMap { $0.medianMs }
        let avg = latencies.isEmpty ? nil : latencies.reduce(0, +) / latencies.count
        return (reachable.count, group.count, avg)
    }

    var totalReachable: Int { platforms.filter { $0.status.isDone && $0.isReachable }.count }
    var totalCount: Int { platforms.count }

    // MARK: - 全部重测
    func runAll() async {
        guard !isRunning else { return }
        isRunning = true
        started = true
        resetAll()
        await run(platforms: platforms)
        isRunning = false
    }

    /// 只重测一个地区
    func runRegion(_ region: ProbeRegion) async {
        guard !isRunning else { return }
        isRunning = true
        started = true
        for i in platforms.indices where platforms[i].region == region {
            platforms[i].rounds = [nil, nil, nil]
            platforms[i].status = .pending
        }
        await run(platforms: platforms.filter { $0.region == region })
        isRunning = false
    }

    private func resetAll() {
        for i in platforms.indices {
            platforms[i].rounds = [nil, nil, nil]
            platforms[i].status = .pending
        }
    }

    /// 分批并发测：每批 8 个平台同时跑，每平台 3 轮顺序跑，出一轮就更新一行
    private func run(platforms targets: [PlatformProbe]) async {
        var index = 0
        while index < targets.count {
            let batch = Array(targets[index..<min(index + batchSize, targets.count)])
            await withTaskGroup(of: Void.self) { group in
                for target in batch {
                    group.addTask { await self.probePlatform(target) }
                }
            }
            index += batchSize
        }
    }

    private func probePlatform(_ target: PlatformProbe) async {
        guard let idx = platforms.firstIndex(where: { $0.id == target.id }) else { return }
        platforms[idx].status = .testing
        var sawResponse = false
        var sawRestricted = false
        for round in 0..<PlatformCatalog.roundsPerPlatform {
            let outcome = await httpHeadProbe(url: target.url, timeout: 6)
            if outcome.status.responded {
                sawResponse = true
                if outcome.status == .restricted { sawRestricted = true }
                platforms[idx].rounds[round] = outcome.latencyMs ?? -1
            } else {
                platforms[idx].rounds[round] = -1
            }
            // 每轮之间歇一小下，让圆点逐个亮起的效果看得见
            if round < PlatformCatalog.roundsPerPlatform - 1 {
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
        if !sawResponse {
            platforms[idx].status = .timeout
        } else if sawRestricted {
            platforms[idx].status = .restricted
        } else {
            platforms[idx].status = .ok
        }
    }

    // MARK: - 全球延迟（本机到各区域代表站点的延迟，1 轮）
    func runLatency() async {
        guard !isLatencyRunning else { return }
        isLatencyRunning = true
        for i in latencyTargets.indices {
            latencyTargets[i].status = .pending
            latencyTargets[i].latencyMs = nil
        }
        await withTaskGroup(of: Void.self) { group in
            for target in latencyTargets {
                group.addTask { await self.probeLatencyTarget(target) }
            }
        }
        isLatencyRunning = false
    }

    private func probeLatencyTarget(_ target: LatencyTargetResult) async {
        guard let idx = latencyTargets.firstIndex(where: { $0.id == target.id }) else { return }
        latencyTargets[idx].status = .testing
        let outcome = await httpHeadProbe(url: target.url, timeout: 8)
        latencyTargets[idx].status = outcome.status
        latencyTargets[idx].latencyMs = outcome.latencyMs
    }
}

struct LatencyTargetResult: Identifiable {
    var id: String { name }
    let name: String
    let region: String
    let url: URL
    var status: ProbeStatus = .pending
    var latencyMs: Int?
}
