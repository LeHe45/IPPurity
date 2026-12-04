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
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var effectiveScheme
    @State private var selectedTab = 0
    @State private var inputIP = ""
    @State private var copied = false
    @State private var isEditing = false
    @State private var drift = false
    @State private var pulsing = false
    @State private var showAllHistory = false
    @State private var showThemeSettings = false
    @State private var showProbInfo = false

    private var lang: AppLanguage { langManager.language }
    private var palette: ThemePalette { themeManager.palette(for: effectiveScheme) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                tabView
                #if os(iOS)
                topBackdrop(safeTop: geo.safeAreaInsets.top)
                glassTabBar
                #endif
            }
        }
        .environment(\.themePalette, palette)
        .task {
            // 进界面就自动开始实时测：连通 44 站循环 + 本机 IP 循环（60 秒静默刷新），
            // 不用点进连通页；首页 hero 的 X/44 从打开起就是实时数字
            connectivityChecker.startLive()
            checker.startLiveIP()
            if checker.report == nil {
                // 刚打开时的自动检测：失败永不弹阻塞弹窗，只留内联“正在检测…”状态
                await checker.checkMyIP(showAlert: false)
            }
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            connectivityChecker.stopLive()
            checker.stopLiveIP()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            connectivityChecker.startLive()
            checker.startLiveIP()
        }
        #endif
        .sheet(isPresented: $showThemeSettings) {
            ThemeSettingsView(lang: lang)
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

    /// AI 标签页图标：macOS 上没有 "brain.head.profile"，用 "brain"
    private var aiTabIcon: String {
        #if os(macOS)
        return "brain"
        #else
        return "brain.head.profile"
        #endif
    }

    private var tabView: some View {
        TabView(selection: $selectedTab) {
            homeView
                .tabItem {
                    Label("tab.home".localized(lang), systemImage: "shield.lefthalf.filled")
                }
                .tag(0)
                #if os(iOS)
                .toolbar(.hidden, for: .tabBar)
                #endif
            ConnectivityView(checker: connectivityChecker, lang: lang)
                .tabItem {
                    Label("tab.connect".localized(lang), systemImage: "network")
                }
                .tag(1)
                #if os(iOS)
                .toolbar(.hidden, for: .tabBar)
                #endif
            AIRiskView(checker: aiRiskChecker, ipChecker: checker, lang: lang)
                .tabItem {
                    Label("tab.ai".localized(lang), systemImage: aiTabIcon)
                }
                .tag(2)
                #if os(iOS)
                .toolbar(.hidden, for: .tabBar)
                #endif
            DeepQueryView(checker: deepQueryChecker, ipChecker: checker, lang: lang)
                .tabItem {
                    Label("tab.deep".localized(lang), systemImage: "doc.text.magnifyingglass")
                }
                .tag(3)
                #if os(iOS)
                .toolbar(.hidden, for: .tabBar)
                #endif
        }
        .tint(Color(red: 0.30, green: 0.80, blue: 0.85))
        #if os(iOS)
        .toolbar(.hidden, for: .tabBar)
        .padding(.bottom, 96)
        #endif
    }

    // MARK: - 顶部状态栏遮罩（iOS）：不透明底色条盖住状态栏区域，
    // 列表上滑时内容从它下面滑过，不会和状态栏时间重叠
    #if os(iOS)
    private func topBackdrop(safeTop: CGFloat) -> some View {
        VStack(spacing: 0) {
            palette.background
                .frame(height: max(safeTop, 0))
            Spacer()
        }
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
    #endif

    // MARK: - 底部毛玻璃标签栏（参考图样式，iOS；macOS 用系统标签栏）
    #if os(iOS)
    private var tabItems: [(icon: String, titleKey: String)] {
        [
            ("shield.lefthalf.filled", "tab.home"),
            ("network", "tab.connect"),
            ("brain.head.profile", "tab.ai"),
            ("slider.horizontal.3", "tab.deep"),
        ]
    }

    private var glassTabBar: some View {
        HStack(spacing: 0) {
            ForEach(Array(tabItems.enumerated()), id: \.offset) { index, item in
                Button { selectedTab = index } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.icon)
                            .font(.system(size: 21, weight: selectedTab == index ? .semibold : .regular))
                        Text(item.titleKey.localized(lang))
                            .font(.system(size: 11, weight: selectedTab == index ? .bold : .medium))
                    }
                    .foregroundColor(selectedTab == index ? palette.accent : palette.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .overlay(alignment: .bottom) {
                        if selectedTab == index {
                            Capsule()
                                .fill(palette.accent)
                                .frame(width: 20, height: 3)
                                .offset(y: 8)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .stroke(
                    LinearGradient(
                        colors: [palette.cardStrokeTop, palette.cardStrokeBottom],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: palette.cardShadow, radius: 16, x: 0, y: 8)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .animation(.easeInOut(duration: 0.2), value: selectedTab)
    }
    #endif

    // MARK: - 首页（参考图样式：hero 大卡 + 纯度概览 + IP 信息 + 风险检测）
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
                        heroCard
                        if let report = checker.report {
                            purityCard(report)
                            ipInfoCard(report)
                            riskCard(report)
                        }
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
            palette.background.ignoresSafeArea()
            Circle()
                .fill(palette.glowBlue)
                .frame(width: w * 0.87, height: w * 0.87)
                .blur(radius: 90)
                .offset(x: -w * 0.36, y: -h * 0.36 + (drift ? 18 : -18))
            Circle()
                .fill(palette.glowTeal)
                .frame(width: w * 0.77, height: w * 0.77)
                .blur(radius: 100)
                .offset(x: w * 0.38, y: -h * 0.09 + (drift ? -14 : 14))
            Circle()
                .fill(palette.glowPurple)
                .frame(width: w * 0.72, height: w * 0.72)
                .blur(radius: 100)
                .offset(x: -w * 0.31, y: h * 0.45)
            Circle()
                .fill(palette.glowOrange)
                .frame(width: w * 0.62, height: w * 0.62)
                .blur(radius: 100)
                .offset(x: w * 0.41, y: h * 0.33 + (drift ? 12 : -12))
            LinearGradient(
                colors: [palette.topSheen, Color.clear],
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

    // MARK: - 顶部标题 + 重新测试 + 主题设置 + 语言切换
    private func header(width: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("app.title".localized(lang))
                    .font(.system(size: min(34, width * 0.088), weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [palette.text, palette.teal],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                Text("app.tagline".localized(lang))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(palette.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            Button {
                Task {
                    await checker.checkMyIP()
                    await connectivityChecker.runAll()
                }
            } label: {
                Label("connect.retest".localized(lang), systemImage: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(palette.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.surfaceStrong)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(palette.stroke, lineWidth: 1))
            }
            Button { showThemeSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(palette.textHigh)
                    .frame(width: 36, height: 36)
                    .background(palette.surfaceStrong)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(palette.stroke, lineWidth: 1))
            }
            Button { langManager.toggle() } label: {
                Text(langManager.language.toggleLabel)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(palette.textHigh)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(palette.surfaceStrong)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(palette.stroke, lineWidth: 1))
            }
        }
    }

    // MARK: - Hero 大卡：地区 + 地球 + 可达大数字 + 实时/完成徽标（点一下进连通页）
    private var heroCard: some View {
        Button { selectedTab = 1 } label: {
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    Spacer()
                    EarthView(size: 240)
                        .offset(x: 84, y: 30)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "mappin.circle.fill")
                            .foregroundColor(palette.accent)
                        Text(heroLocation)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(palette.textHigh)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(palette.textTertiary)
                    }
                    Text("\(connectivityChecker.totalReachable)/\(connectivityChecker.totalCount)")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundColor(palette.text)
                        .contentTransition(.numericText())
                    Text("connect.reachable".localized(lang))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(palette.textSecondary)
                    Spacer(minLength: 0)
                    liveBadge
                }
                .padding(20)
            }
            .frame(height: 196)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .glassCard()
    }

    /// Hero 左上角的地区：国家 · 城市（参考图“中国 · 北京”那种格式）
    private var heroLocation: String {
        guard let report = checker.report else { return "-" }
        let countryName = lang.locale.localizedString(forRegionCode: report.countryCode) ?? report.country
        let place = report.city.isEmpty || report.city == "-" ? report.region : report.city
        return [countryName, place].filter { !$0.isEmpty && $0 != "-" }.joined(separator: " · ")
    }

    /// 实时徽标：测着是“实时检测中 · 第 N 轮”（呼吸点），停了是绿色“测试完成”
    private var liveBadge: some View {
        HStack(spacing: 6) {
            if connectivityChecker.isRunning {
                PulsingDot(color: palette.success)
                Text("connect.live".localized(lang)
                    .replacingOccurrences(of: "{n}", with: "\(connectivityChecker.liveCycle + 1)"))
                    .contentTransition(.numericText())
            } else if connectivityChecker.started {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(palette.success)
                Text("connect.done".localized(lang))
            } else {
                Text("-")
            }
        }
        .font(.system(size: 13, weight: .bold))
        .foregroundColor(palette.textHigh)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(palette.success.opacity(0.15))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(palette.success.opacity(0.35), lineWidth: 1))
    }

    // MARK: - 纯度概览：三个概率 + 进度条（参考图样式）
    private func purityCard(_ report: IPReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardTitleRow(icon: "chart.bar.fill", title: "purity.title".localized(lang))
                Button { showProbInfo = true } label: {
                    Image(systemName: "questionmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(palette.textFaint)
                }
            }
            HStack(spacing: 0) {
                ProbabilityCell(
                    title: "prob.purity".localized(lang),
                    value: report.purityProbability,
                    color: report.level.color
                )
                Divider()
                    .background(palette.divider)
                    .frame(height: 44)
                    .padding(.horizontal, 10)
                ProbabilityCell(
                    title: "prob.hosting".localized(lang),
                    value: report.hostingProbability,
                    color: report.hostingProbability >= 80
                        ? Color(red: 1.00, green: 0.55, blue: 0.20)
                        : palette.teal
                )
                Divider()
                    .background(palette.divider)
                    .frame(height: 44)
                    .padding(.horizontal, 10)
                ProbabilityCell(
                    title: "prob.proxy".localized(lang),
                    value: report.proxyProbability,
                    color: report.proxyProbability >= 80
                        ? Color(red: 1.00, green: 0.30, blue: 0.35)
                        : palette.teal
                )
            }
        }
        .padding(16)
        .glassCard()
        .alert(Text("purity.title".localized(lang)), isPresented: $showProbInfo) {
            Button("alert.ok".localized(lang)) {}
        } message: {
            Text("footer.prob.note".localized(lang))
        }
    }

    // MARK: - IP 信息：国家 / 地区 / 城市三列（参考图样式）
    private func ipInfoCard(_ report: IPReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitleRow(icon: "cube.fill", title: "ipinfo.title".localized(lang))
            HStack(spacing: 0) {
                infoColumn(
                    icon: "globe",
                    label: "deep.field.country".localized(lang),
                    value: lang.locale.localizedString(forRegionCode: report.countryCode) ?? report.country
                )
                Divider()
                    .background(palette.divider)
                    .frame(height: 44)
                    .padding(.horizontal, 10)
                infoColumn(
                    icon: "mappin",
                    label: "deep.field.region".localized(lang),
                    value: report.region
                )
                Divider()
                    .background(palette.divider)
                    .frame(height: 44)
                    .padding(.horizontal, 10)
                infoColumn(
                    icon: "building.2",
                    label: "deep.field.city".localized(lang),
                    value: report.city
                )
            }
        }
        .padding(16)
        .glassCard()
    }

    private func infoColumn(icon: String, label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(palette.textSecondary)
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(palette.textSecondary)
            }
            Text(value.isEmpty || value == "-" ? "-" : value)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 风险检测：网络风险 + 当前 IP 属性两格（参考图样式）
    private func riskCard(_ report: IPReport) -> some View {
        let risk = networkRisk(report.level)
        return VStack(alignment: .leading, spacing: 14) {
            CardTitleRow(icon: "shield.fill", title: "risk.title".localized(lang))
            HStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(risk.color)
                        .frame(width: 40, height: 40)
                        .background(risk.color.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("risk.network".localized(lang))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(palette.textSecondary)
                        HStack(spacing: 5) {
                            Text(risk.text)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(palette.text)
                            Circle()
                                .fill(risk.color)
                                .frame(width: 7, height: 7)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider()
                    .background(palette.divider)
                    .frame(height: 44)
                    .padding(.horizontal, 12)
                HStack(spacing: 10) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(palette.textSecondary)
                        .frame(width: 40, height: 40)
                        .background(palette.surfaceStrong)
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("risk.iptype".localized(lang))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(palette.textSecondary)
                        Text(report.ipTypeText(lang: lang))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .glassCard()
    }

    /// 网络风险：等级纯净/良好 = 安全，一般 = 一般，较差/污染 = 有风险
    private func networkRisk(_ level: PurityLevel) -> (text: String, color: Color) {
        switch level {
        case .pure, .good:
            return ("risk.safe".localized(lang), palette.success)
        case .fair:
            return ("risk.general".localized(lang), palette.warning)
        case .poor, .polluted:
            return ("risk.risky".localized(lang), palette.danger)
        }
    }

    // MARK: - 查询输入
    private var searchCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(isEditing ? palette.teal : palette.textMuted)
                TextField("search.placeholder".localized(lang), text: $inputIP, onEditingChanged: { isEditing = $0 })
                    #if os(iOS)
                    .keyboardType(.numbersAndPunctuation)
                    .autocapitalization(.none)
                    #endif
                    .disableAutocorrection(true)
                    .foregroundColor(palette.text)
                    .onSubmit { Task { await checker.check(ip: inputIP) } }
                if !inputIP.isEmpty {
                    Button { inputIP = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(palette.textMuted)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        isEditing
                            ? palette.teal.opacity(0.6)
                            : palette.strokeSoft,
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

    // MARK: - 检测结果：当前 IP + 结论（概率已在上面的纯度概览卡里，不重复放）
    private func resultView(_ report: IPReport) -> some View {
        let items = report.scenarios(lang: lang)
        return VStack(spacing: 14) {
            // 当前 IP + 结论（并在一张卡里：等级、建议、历史里的数字都从这三个概率来，不会各说各话）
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
                        .foregroundColor(palette.text)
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
                            .foregroundColor(copied ? report.level.color : palette.text)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(copied ? report.level.color.opacity(0.15) : palette.surfaceStrong)
                            .clipShape(Capsule())
                    }
                }
                Divider().background(palette.divider)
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
                            .foregroundColor(palette.textMuted)
                        Text(report.verdict(lang: lang))
                            .font(.subheadline)
                            .foregroundColor(palette.textHigh)
                    }
                }
            }
            .padding(14)
            .glassCard()

            // 适用场景（2×2 网格，省一半高度）
            VStack(alignment: .leading, spacing: 12) {
                Text("scenarios.title".localized(lang))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(palette.text)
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
                .foregroundColor(palette.textTertiary)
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
                .progressViewStyle(CircularProgressViewStyle(tint: palette.text))
            Text("loading".localized(lang))
                .font(.subheadline)
                .foregroundColor(palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .glassCard()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "shield.checkerboard")
                .font(.system(size: 44))
                .foregroundColor(palette.textFaint)
            // 自动检测失败时只显示内联“正在检测…”状态，不弹阻塞弹窗；
            // 有上次结果时这里不显示（直接走 resultView），结果会被保留
            Text(checker.autoStatusMessage ?? "empty".localized(lang))
                .font(.subheadline)
                .foregroundColor(palette.textMuted)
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
                    .foregroundColor(palette.text)
                Spacer()
                Button { checker.clearHistory() } label: {
                    Text("history.clear".localized(lang))
                }
                    .font(.subheadline)
                    .foregroundColor(palette.textSecondary)
            }
            ForEach(showAllHistory ? checker.history : Array(checker.history.prefix(3))) { item in
                Button {
                    Task { await checker.check(ip: item.ip) }
                } label: {
                    HStack {
                        Text(item.ip)
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundColor(palette.text)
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
                                .foregroundColor(palette.textHigh)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(palette.textTertiary)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                if item.id != checker.history.last?.id {
                    Divider().background(palette.divider)
                }
            }
            if checker.history.count > 3 {
                Button { showAllHistory.toggle() } label: {
                    Text((showAllHistory ? "history.showLess" : "history.showAll").localized(lang))
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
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
                .fill(palette.divider)
                .frame(height: 1)
                .padding(.horizontal, 8)
            Text("footer.prob.note".localized(lang))
                .font(.caption)
                .foregroundColor(palette.textTertiary)
                .multilineTextAlignment(.center)
            Text("footer.orig".localized(lang))
                .font(.caption)
                .foregroundColor(palette.textTertiary)
                .multilineTextAlignment(.center)
            Text("footer.law".localized(lang))
                .font(.caption)
                .foregroundColor(palette.textTertiary)
                .multilineTextAlignment(.center)
            Text("footer.version".localized(lang))
                .font(.caption)
                .foregroundColor(palette.textFaint)
        }
    }
}
