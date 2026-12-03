import SwiftUI

struct ContentView: View {
    @StateObject private var checker = IPChecker()
    @State private var inputIP = ""
    @State private var copied = false
    @State private var isEditing = false
    @State private var drift = false
    @State private var pulsing = false

    var body: some View {
        GeometryReader { geo in
            let screenW = geo.size.width
            let screenH = geo.size.height
            let isNarrow = screenW < 360
            let isShort = screenH < 700
            let hPad: CGFloat = isNarrow ? 16 : 20
            let vSpace: CGFloat = isShort ? 14 : 20
            let ringSize: CGFloat = min(216, max(164, (screenW - 72) * 0.62))
            ZStack {
                background(size: geo.size)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: vSpace) {
                        header(width: screenW)
                        searchCard
                        if checker.isLoading {
                            loadingCard
                        } else if let report = checker.report {
                            resultView(report, ringSize: ringSize)
                        } else {
                            emptyState
                        }
                        if !checker.history.isEmpty {
                            historyCard
                        }
                        footer
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
            }
        }
        .task {
            if checker.report == nil {
                await checker.checkMyIP()
            }
        }
        .alert("查询失败", isPresented: Binding(
            get: { checker.errorMessage != nil },
            set: { if !$0 { checker.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { checker.errorMessage = nil }
        } message: {
            Text(checker.errorMessage ?? "")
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

    // MARK: - 顶部标题
    private func header(width: CGFloat) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("IP 纯度")
                    .font(.system(size: min(36, width * 0.092), weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, Color(red: 0.65, green: 0.95, blue: 0.9)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                Text("IP PURITY CHECK")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .tracking(3)
                    .foregroundColor(.white.opacity(0.45))
            }
            Spacer()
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
                TextField("输入 IP 地址，例如 8.8.8.8", text: $inputIP, onEditingChanged: { isEditing = $0 })
                    .keyboardType(.numbersAndPunctuation)
                    .autocapitalization(.none)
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
                    Label("检测该 IP", systemImage: "checkmark.shield.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())

                Button {
                    Task { await checker.checkMyIP() }
                } label: {
                    Label("本机 IP", systemImage: "location.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 检测结果
    private func resultView(_ report: IPReport, ringSize: CGFloat) -> some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(report.level.color)
                            .frame(width: 7, height: 7)
                            .shadow(color: report.level.color.opacity(0.8), radius: 4, x: 0, y: 0)
                        Text("当前 IP")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.5))
                    }
                    Text(report.ip)
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .foregroundColor(.white)
                }
                Spacer()
                Button {
                    UIPasteboard.general.string = report.ip
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                } label: {
                    Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(copied ? report.level.color : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(copied ? report.level.color.opacity(0.15) : Color.white.opacity(0.1))
                        .clipShape(Capsule())
                }
            }
            .padding(16)
            .glassCard()

            ScoreRingView(score: report.score, level: report.level, size: ringSize)
                .padding(.vertical, 8)

            // 五档刻度
            HStack(spacing: 12) {
                ForEach(PurityLevel.allCases, id: \.self) { lv in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(lv.color)
                            .frame(width: 6, height: 6)
                        Text(lv.rawValue)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(report.level == lv ? .white : .white.opacity(0.45))
                    }
                    .opacity(report.level == lv ? 1 : 0.6)
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 14))
                    .foregroundColor(report.level.color)
                Text(report.level.advice)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.8))
                    .multilineTextAlignment(.leading)
            }
            .padding(16)
            .glassCard()

            if !report.deductions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("扣分明细")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                    ForEach(report.deductions, id: \.title) { item in
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13))
                                .foregroundColor(.orange)
                                .frame(width: 28, height: 28)
                                .background(Color.orange.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(item.title)
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.85))
                            Spacer()
                            Text("-\(item.points)")
                                .font(.subheadline.bold())
                                .foregroundColor(.orange)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.orange.opacity(0.15))
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(16)
                .glassCard()
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                InfoTile(icon: "mappin.and.ellipse", title: "位置", value: report.locationText.isEmpty ? "-" : report.locationText)
                InfoTile(icon: "network", title: "运营商", value: report.isp)
                InfoTile(icon: "number", title: "ASN", value: report.asn)
                InfoTile(icon: "building.2", title: "IP 类型", value: report.ipTypeText)
                InfoTile(icon: "eye.slash", title: "代理 / VPN", value: report.isProxy ? "是" : "否", alert: report.isProxy)
                InfoTile(icon: "server.rack", title: "机房 IP", value: report.isHosting ? "是" : "否", alert: report.isHosting)
                InfoTile(icon: "clock", title: "时区", value: report.timezone)
                InfoTile(icon: "location", title: "经纬度", value: coordinateText(report))
            }

            Text("检测时间：\(report.checkedAt.formatted(date: .numeric, time: .shortened))  ·  数据：ipwho.is + ip-api.com")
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
            Text("正在查询 IP 信息…")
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
            Text("点「本机 IP」开始检测，或输入任意 IP 查询")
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
                Text("检测历史")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button("清空") { checker.clearHistory() }
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.6))
            }
            ForEach(checker.history) { item in
                Button {
                    Task { await checker.check(ip: item.ip) }
                } label: {
                    HStack {
                        Text(item.ip)
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundColor(.white)
                        Spacer()
                        Text(item.level.rawValue)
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
                            Text("\(item.score)")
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
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - 页脚
    private var footer: some View {
        VStack(spacing: 10) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 8)
            Text("纯度评分仅供参考：100 起扣，代理 -50、机房 -40、移动 -10")
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            Text("乐何原创 · 仅供学习，禁止商业用途")
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            Text("须符合中国大陆内地相应的法律法规，禁止从事违法行为")
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            Text("IPPurity · v1.0")
                .font(.caption)
                .foregroundColor(.white.opacity(0.3))
        }
    }
}
