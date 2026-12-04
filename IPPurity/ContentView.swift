import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ContentView: View {
    @StateObject private var checker = IPChecker()
    @StateObject private var langManager = LanguageManager()
    @StateObject private var connectivityChecker = ConnectivityChecker()
    @StateObject private var aiRiskChecker = AIRiskChecker()
    @StateObject private var deepQueryChecker = DeepQueryChecker()
    @State private var selectedTab = 0
    @State private var inputIP = ""
    @State private var copied = false
    @State private var isEditing = false
    @State private var drift = false
    @State private var pulsing = false
    @State private var showAllHistory = false

    private var lang: AppLanguage { langManager.language }

    var body: some View {
        TabView(selection: $selectedTab) {
            homeView
                .tabItem {
                    Label("tab.home".localized(lang), systemImage: "shield.lefthalf.filled")
                }
                .tag(0)
            ConnectivityView(checker: connectivityChecker, lang: lang)
                .tabItem {
                    Label("tab.connect".localized(lang), systemImage: "network")
                }
                .tag(1)
            AIRiskView(checker: aiRiskChecker, ipChecker: checker, lang: lang)
                .tabItem {
                    Label("tab.ai".localized(lang), systemImage:
                        #if os(macOS)
                        "brain"
                        #else
                        "brain.head.profile"
                        #endif
                    )
                }
                .tag(2)
            DeepQueryView(checker: deepQueryChecker, ipChecker: checker, lang: lang)
                .tabItem {
                    Label("tab.deep".localized(lang), systemImage: "doc.text.magnifyingglass")
                }
                .tag(3)
        }
        .tint(Color(red: 0.30, green: 0.80, blue: 0.85))
        .task {
            if checker.report == nil {
                await checker.checkMyIP()
            }
        }
        .alert(Text("alert.failed".localized(lang)), isPresented: Binding(
            get: { checker.errorMessage != nil },
            set: { if !$0 { checker.errorMessage = nil } }
        )) {
            Button(role: .cancel) { checker.errorMessage = nil } label: {
                Text("alert.ok".localized(lang))
            }
        } message: {
            Text(checker.errorMessage ?? "")
        }
    }

    // MARK: - 首页（v1.1 原样保留）
    private var homeView: some View {
        GeometryReader { geo in
            let screenW = geo.size.width
            let screenH = geo.size.height
            let isNarrow = screenW < 360
            let isShort = screenH < 700
            let hPad: CGFloat = isNarrow ? 16 : 20
            let vSpace: CGFloat = isShort ? 10 : 14
            ZStack {
                background(size: geo.size)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: vSpace) {
                        header(width: screenW)
                        searchCard
                        if checker.isLoading {
                            loadingCard
                        } else if let report = checker.report {
                            resultView(report)
                        } else {
                            emptyState
                        }
                        if !checker.history.isEmpty {
                            historyCard
                        }
                        footer
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
                }
            }
        }
    }

    // MARK: - 背景：四色光晕缓慢漂移（位置按屏幕尺寸等比，大小屏都不留死黑）
    private func background(size: CGSize) -> some View {
        let w = size.width
        let h = size.height
        return ZStack {
            Color(red: 0.03, green: 0.04, blue: 0.09).ignoresSafeArea()
            Circle()
                .fill(Color(red: 0.15, green: 0.45, blue: 0.9).opacity(0.4))
                .frame(width: w * 0.87, height: w * 0.87)
                .blur(radius: 90)
                .offset(x: -w * 0.36, y: -h * 0.36 + (drift ? 18 : -18))
            Circle()
                .fill(Color(red: 0.1, green: 0.8, blue: 0.7).opacity(0.25))
                .frame(width: w * 0.77, height: w * 0.77)
                .blur(radius: 100)
                .offset(x: w * 0.38, y: -h * 0.09 + (drift ? -14 : 14))
            Circle()
                .fill(Color(red: 0.55, green: 0.3, blue: 0.9).opacity(0.22))
                .frame(width: w * 0.72, height: w * 0.72)
                .blur(radius: 100)
                .offset(x: -w * 0.31, y: h * 0.45)
            Circle()
                .fill(Color(red: 1.0, green: 0.65, blue: 0.25).opacity(0.12))
                .frame(width: w * 0.62, height: w * 0.62)
                .blur(radius: 100)
                .offset(x: w * 0.41, y: h * 0.33 + (drift ? 12 : -12))
            LinearGradient(
                colors: [Color.white.opacity(0.05), Color.clear],
                startPoint: .top, endPoint: .center
            )
            .ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 10).repeatForever(autoreverses: true)) {
                drift.toggle()
            }
        }
    }

    // MARK: - 顶部标题 + 语言切换
    private func header(width: CGFloat) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("app.title".localized(lang))
                    .font(.system(size: min(36, width * 0.092), weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, Color(red: 0.65, green: 0.95, blue: 0.9)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                Text("app.subtitle".localized(lang))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .tracking(3)
                    .foregroundColor(.white.opacity(0.45))
            }
            Spacer()
            Button { langManager.toggle() } label: {
                Text(langManager.language.toggleLabel)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
            }
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: width < 360 ? 26 : 30))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 0.3, green: 0.85, blue: 0.8), Color(red: 0.4, green: 0.55, blue: 1.0)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .frame(width: width < 360 ? 48 : 56, height: width < 360 ? 48 : 56)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.25), Color.white.opacity(0.05)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color(red: 0.3, green: 0.8, blue: 0.85).opacity(0.35), radius: 14, x: 0, y: 6)
        }
    }

    // MARK: - 查询输入
    private var searchCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(isEditing ? Color(red: 0.45, green: 0.85, blue: 0.8) : .white.opacity(0.5))
                TextField("search.placeholder".localized(lang), text: $inputIP, onEditingChanged: { isEditing = $0 })
                    #if os(iOS)
                    .keyboardType(.numbersAndPunctuation)
                    .autocapitalization(.none)
                    #endif
                    .disableAutocorrection(true)
                    .foregroundColor(.white)
                    .onSubmit { Task { await checker.check(ip: inputIP) } }
                if !inputIP.isEmpty {
                    Button { inputIP = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        isEditing
                            ? Color(red: 0.45, green: 0.85, blue: 0.8).opacity(0.6)
                            : Color.white.opacity(0.06),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: isEditing ? Color(red: 0.3, green: 0.8, blue: 0.8).opacity(0.25) : Color.clear,
                radius: 10, x: 0, y: 0
            )

            HStack(spacing: 12) {
                Button {
                    Task { await checker.check(ip: inputIP) }
                } label: {
                    Label("button.check".localized(lang), systemImage: "checkmark.shield.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())

                Button {
                    Task { await checker.checkMyIP() }
                } label: {
                    Label("button.myip".localized(lang), systemImage: "location.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 检测结果：概率直接给，全部数字同源
    private func resultView(_ report: IPReport) -> some View {
        let items = report.scenarios(lang: lang)
        return VStack(spacing: 14) {
            // 当前 IP + 三个概率 + 结论（并在一张卡里：等级、建议、历史里的数字都从这三个概率来，不会各说各话）
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(report.level.color)
                        .frame(width: 7, height: 7)
                        .shadow(color: report.level.color.opacity(0.8), radius: 4, x: 0, y: 0)
                    Text(report.ip)
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .foregroundColor(.white)
                    Spacer()
                    Button {
                        #if os(macOS)
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(report.ip, forType: .string)
                        #else
                        UIPasteboard.general.string = report.ip
                        #endif
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? "copied".localized(lang) : "copy".localized(lang), systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(copied ? report.level.color : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(copied ? report.level.color.opacity(0.15) : Color.white.opacity(0.1))
                            .clipShape(Capsule())
                    }
                }
                Divider().background(Color.white.opacity(0.08))
                HStack(spacing: 12) {
                    ProbabilityCell(
                        title: "prob.purity".localized(lang),
                        value: report.purityProbability,
                        color: report.level.color
                    )
                    ProbabilityCell(
                        title: "prob.hosting".localized(lang),
                        value: report.hostingProbability,
                        color: report.hostingProbability >= 80
                            ? Color(red: 1.00, green: 0.55, blue: 0.20)
                            : Color(red: 0.30, green: 0.80, blue: 0.85)
                    )
                    ProbabilityCell(
                        title: "prob.proxy".localized(lang),
                        value: report.proxyProbability,
                        color: report.proxyProbability >= 80
                            ? Color(red: 1.00, green: 0.30, blue: 0.35)
                            : Color(red: 0.30, green: 0.80, blue: 0.85)
                    )
                }
                HStack(alignment: .top, spacing: 10) {
                    Text(report.level.displayName(lang))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(report.level.color)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(report.level.color.opacity(0.14))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(report.level.color.opacity(0.35), lineWidth: 1))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("verdict.title".localized(lang))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                        Text(report.verdict(lang: lang))
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
            }
            .padding(14)
            .glassCard()

            // 适用场景（2×2 网格，省一半高度）
            VStack(alignment: .leading, spacing: 12) {
                Text("scenarios.title".localized(lang))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(items) { item in
                        ScenarioCell(result: item, lang: lang)
                    }
                }
            }
            .padding(14)
            .glassCard()

            // 详情
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                InfoTile(icon: "mappin.and.ellipse", title: "tile.location".localized(lang), value: report.locationText(lang: lang).isEmpty ? "-" : report.locationText(lang: lang))
                InfoTile(icon: "network", title: "tile.isp".localized(lang), value: report.isp)
                InfoTile(icon: "number", title: "tile.asn".localized(lang), value: report.asn)
                InfoTile(icon: "building.2", title: "tile.iptype".localized(lang), value: report.ipTypeText(lang: lang))
                InfoTile(icon: "eye.slash", title: "tile.proxy".localized(lang), value: report.isProxy ? "bool.yes".localized(lang) : "bool.no".localized(lang), alert: report.isProxy)
                InfoTile(icon: "server.rack", title: "tile.hosting".localized(lang), value: report.isDatacenter ? "bool.yes".localized(lang) : "bool.no".localized(lang), alert: report.isDatacenter)
                InfoTile(icon: "clock", title: "tile.timezone".localized(lang), value: report.timezone)
                InfoTile(icon: "location", title: "tile.coords".localized(lang), value: coordinateText(report))
            }

            Text(String(format: "checked.at".localized(lang), report.checkedAt.formatted(date: .numeric, time: .shortened)))
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
        }
    }

    private func coordinateText(_ report: IPReport) -> String {
        guard let lat = report.latitude, let lon = report.longitude else { return "-" }
        return String(format: "%.2f, %.2f", lat, lon)
    }

    // MARK: - 加载 / 空状态
    private var loadingCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color(red: 0.3, green: 0.85, blue: 0.8).opacity(0.15))
                    .frame(width: 76, height: 76)
                Image(systemName: "shield.fill")
                    .font(.system(size: 30))
                    .foregroundColor(Color(red: 0.45, green: 0.85, blue: 0.8))
                    .scaleEffect(pulsing ? 1.12 : 1.0)
                    .opacity(pulsing ? 0.9 : 0.55)
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                    pulsing.toggle()
                }
            }
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
            Text("loading".localized(lang))
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .glassCard()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "shield.checkerboard")
                .font(.system(size: 44))
                .foregroundColor(.white.opacity(0.35))
            Text("empty".localized(lang))
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.55))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .glassCard()
    }

    // MARK: - 历史记录
    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("history.title".localized(lang))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button { checker.clearHistory() } label: {
                    Text("history.clear".localized(lang))
                }
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.6))
            }
            ForEach(showAllHistory ? checker.history : Array(checker.history.prefix(3))) { item in
                Button {
                    Task { await checker.check(ip: item.ip) }
                } label: {
                    HStack {
                        Text(item.ip)
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundColor(.white)
                        Spacer()
                        Text(item.level.displayName(lang))
                            .font(.caption.bold())
                            .foregroundColor(item.level.color)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(item.level.color.opacity(0.15))
                            .clipShape(Capsule())
                        HStack(spacing: 4) {
                            Circle()
                                .fill(item.level.color)
                                .frame(width: 6, height: 6)
                            Text("\(item.purityProbability)%")
                                .font(.subheadline.bold())
                                .foregroundColor(.white.opacity(0.85))
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                if item.id != checker.history.last?.id {
                    Divider().background(Color.white.opacity(0.08))
                }
            }
            if checker.history.count > 3 {
                Button { showAllHistory.toggle() } label: {
                    Text((showAllHistory ? "history.showLess" : "history.showAll").localized(lang))
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)
            }
        }
        .padding(14)
        .glassCard()
    }

    // MARK: - 页脚
    private var footer: some View {
        VStack(spacing: 8) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 8)
            Text("footer.prob.note".localized(lang))
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            Text("footer.orig".localized(lang))
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            Text("footer.law".localized(lang))
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            Text("footer.version".localized(lang))
                .font(.caption)
                .foregroundColor(.white.opacity(0.3))
        }
    }
}
