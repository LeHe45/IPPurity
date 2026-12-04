import Foundation

/// 连通性检测器：按地区分组，每平台 3 轮探测，逐轮实时出结果；
/// 测完自动循环（实时监控），随 App 前后台启停（首页 hero 卡也要实时显示）。
@MainActor
final class ConnectivityChecker: ObservableObject {
    @Published var platforms: [PlatformProbe] = PlatformCatalog.all
    @Published var latencyTargets: [LatencyTargetResult] = PlatformCatalog.latencyTargets.map {
        LatencyTargetResult(name: $0.name, region: $0.region, url: $0.url)
    }
    @Published var isRunning = false   // 实时循环进行中（兼容旧 UI 的“进行中”语义）
    @Published var isLatencyRunning = false
    @Published var started = false
    @Published var liveCycle = 0       // 已完成的整轮数

    var isLive: Bool { liveTask != nil }
    private var liveTask: Task<Void, Never>?
    private var probingIDs = Set<String>()

    private let batchSize = 8
    private let cycleGapNanoseconds: UInt64 = 2_000_000_000  // 每轮之间歇 2 秒

    // MARK: - 分组统计（实时算：每出一个结果就变；以最近跑完的状态为准，重测时不闪变）
    func platforms(in region: ProbeRegion) -> [PlatformProbe] {
        platforms.filter { $0.region == region }
    }

    /// 某组：可达数 / 总数 / 平均延迟（只算已测完且可达的）
    func stats(for region: ProbeRegion) -> (reachable: Int, total: Int, avgMs: Int?) {
        let group = platforms(in: region)
        let done = group.filter { $0.isDone }
        let reachable = done.filter { $0.isReachable }
        let latencies = reachable.compactMap { $0.medianMs }
        let avg = latencies.isEmpty ? nil : latencies.reduce(0, +) / latencies.count
        return (reachable.count, group.count, avg)
    }

    var totalReachable: Int { platforms.filter { $0.isDone && $0.isReachable }.count }
    var totalCount: Int { platforms.count }

    // MARK: - 实时循环
    func startLive() {
        guard liveTask == nil else { return }
        started = true
        isRunning = true
        liveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.runCycle()
                if Task.isCancelled { break }
                self.liveCycle += 1
                try? await Task.sleep(nanoseconds: self.cycleGapNanoseconds)
            }
            self.isRunning = false
        }
    }

    func stopLive() {
        liveTask?.cancel()
        liveTask = nil
        isRunning = false
    }

    // MARK: - 全部重测（停掉循环，清掉结果，重新开始实时循环）
    func runAll() async {
        stopLive()
        resetAll()
        liveCycle = 0
        startLive()
    }

    /// 只重测一个地区（单次，不干扰实时循环；循环里正在测的站跳过）
    func runRegion(_ region: ProbeRegion) async {
        started = true
        let targets = platforms.filter { $0.region == region }
        await withTaskGroup(of: Void.self) { group in
            for target in targets {
                group.addTask { await self.probePlatform(target) }
            }
        }
    }

    private func resetAll() {
        for i in platforms.indices {
            platforms[i].rounds = [nil, nil, nil]
            platforms[i].status = .pending
            platforms[i].lastStatus = .pending
            platforms[i].probingRound = nil
            platforms[i].prefersGET = false
        }
    }

    /// 一整轮：44 站分批并发 + 全球延迟并行跑，每轮结果实时刷。
    /// 延迟不等 44 站跑完（之前串行要等一整轮，延迟区半天全是“-”）。
    /// 注意：async let 的两个绑定必须都在本作用域内 await，不能中途 return，
    /// 否则编译报错（async let 从未被 await）。
    private func runCycle() async {
        async let platformCycle: Void = run(platforms: platforms)
        async let latencyCycle: Void = runLatencyCycle()
        await platformCycle
        await latencyCycle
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
            if Task.isCancelled { return }
            index += batchSize
        }
    }

    private func probePlatform(_ target: PlatformProbe) async {
        guard probingIDs.insert(target.id).inserted else { return }
        defer { probingIDs.remove(target.id) }
        guard let idx = platforms.firstIndex(where: { $0.id == target.id }) else { return }
        // 重测不清空旧轮次：上一轮的数字一直留着，新一轮每完成就地覆盖，数字持续更新不断档
        platforms[idx].status = .testing
        var sawResponse = false
        var sawRestricted = false
        var sawFailed = false
        for round in 0..<PlatformCatalog.roundsPerPlatform {
            if Task.isCancelled {
                platforms[idx].probingRound = nil
                return
            }
            platforms[idx].probingRound = round
            let (outcome, prefersGET) = await httpConnectivityProbe(
                url: target.url,
                preferGET: platforms[idx].prefersGET
            )
            if Task.isCancelled {
                // 被取消（切后台或重测）：别写结果，别改状态，上一轮的数字原样留着
                platforms[idx].probingRound = nil
                return
            }
            if prefersGET { platforms[idx].prefersGET = true }
            if outcome.status.responded {
                sawResponse = true
                if outcome.status == .restricted { sawRestricted = true }
                platforms[idx].rounds[round] = outcome.latencyMs ?? -1
            } else {
                if outcome.status == .failed { sawFailed = true }
                platforms[idx].rounds[round] = -1
            }
            // 每轮之间歇一小下，让圆点逐个亮起的效果看得见
            if round < PlatformCatalog.roundsPerPlatform - 1 {
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
        platforms[idx].probingRound = nil
        let final: ProbeStatus
        if !sawResponse {
            // 超时和失败分开：超时是没回音，失败是请求本身出错（DNS、网络不可达等）
            final = sawFailed ? .failed : .timeout
        } else if sawRestricted {
            final = .restricted
        } else {
            final = .ok
        }
        platforms[idx].status = final
        platforms[idx].lastStatus = final
    }

    // MARK: - 全球延迟（本机到各区域代表站点的延迟，每站 3 轮取最快）
    func runLatency() async {
        guard !isLatencyRunning else { return }
        isLatencyRunning = true
        for i in latencyTargets.indices {
            latencyTargets[i].status = .pending
            latencyTargets[i].latencyMs = nil
        }
        await runLatencyCycle()
        isLatencyRunning = false
    }

    /// 全球延迟一轮：13 站并行，每站 3 轮取最快；不清空旧数字，有新结果就地覆盖（实时循环用）
    private func runLatencyCycle() async {
        await withTaskGroup(of: Void.self) { group in
            for target in latencyTargets {
                group.addTask { await self.probeLatencyTarget(target) }
            }
        }
    }

    private func probeLatencyTarget(_ target: LatencyTargetResult) async {
        guard let idx = latencyTargets.firstIndex(where: { $0.id == target.id }) else { return }
        latencyTargets[idx].status = .testing
        // 每站 3 轮取最快（去抖动、压异常值），每轮出数就地更新，不用等 3 轮跑完；
        // 用 GET Range 直测，不走 HEAD（个别站会把 HEAD 挂起拖慢）；超时 6 秒，
        // 不回音的站及时标超时/失败，不一直“-”吊着。
        // 量的是整次 HTTP 请求耗时（含 DNS 与建连），不是纯 TCP 建连——见界面副标题。
        var best: Int? = nil
        var sawResponse = false
        var sawRestricted = false
        var sawFailed = false
        for round in 0..<3 {
            if Task.isCancelled { return }
            let (outcome, _) = await httpConnectivityProbe(url: target.url, preferGET: true, getTimeout: 6)
            if Task.isCancelled { return }
            if outcome.status.responded {
                sawResponse = true
                if outcome.status == .restricted { sawRestricted = true }
                if let ms = outcome.latencyMs {
                    best = min(best ?? ms, ms)
                    latencyTargets[idx].latencyMs = best
                }
            } else if outcome.status == .failed {
                sawFailed = true
            }
            if round < 2 {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        let final: ProbeStatus
        if !sawResponse {
            // 超时和失败分开：超时是没回音，失败是请求本身出错（DNS、网络不可达等）
            final = sawFailed ? .failed : .timeout
        } else if sawRestricted {
            final = .restricted
        } else {
            final = .ok
        }
        latencyTargets[idx].status = final
        if !sawResponse { latencyTargets[idx].latencyMs = nil }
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
