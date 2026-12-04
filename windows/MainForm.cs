using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace IPPurity;

/// <summary>青→蓝渐变主按钮（对应 iOS 版 PrimaryButtonStyle）。</summary>
internal sealed class GradientButton : Button
{
    public GradientButton()
    {
        FlatStyle = FlatStyle.Flat;
        FlatAppearance.BorderSize = 0;
        ForeColor = Color.White;
        Font = new Font("Microsoft YaHei", 11, FontStyle.Bold);
        Cursor = Cursors.Hand;
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        using var brush = new LinearGradientBrush(ClientRectangle,
            Color.FromArgb(0x1A, 0xBF, 0xA6), Color.FromArgb(0x40, 0x66, 0xFF),
            LinearGradientMode.Horizontal);
        using var path = RoundedRect(ClientRectangle, 12);
        g.FillPath(brush, path);
        TextRenderer.DrawText(g, Text, Font, ClientRectangle, ForeColor,
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
    }

    private static GraphicsPath RoundedRect(Rectangle rect, int radius)
    {
        var path = new GraphicsPath();
        path.AddArc(rect.X, rect.Y, radius, radius, 180, 90);
        path.AddArc(rect.Right - radius, rect.Y, radius, radius, 270, 90);
        path.AddArc(rect.Right - radius, rect.Bottom - radius, radius, radius, 0, 90);
        path.AddArc(rect.X, rect.Bottom - radius, radius, radius, 90, 90);
        path.CloseFigure();
        return path;
    }
}

/// <summary>
/// 主界面 v2.0：顶部搜索卡 + TabControl 四个 Tab（检测 / 连通 / AI 风险 / 深度）。
/// 界面全部用代码搭建，不依赖设计器 .resx。
/// 主题三档（深色 / 浅色 / 跟随系统，默认深色参考图样式，见 ThemeSettings.cs）；
/// 检测页有 Hero 大卡（地区 + 可达 X/44 大数字 + 实时/完成徽标，点一下进连通页）、
/// 三个概率条、IP 信息三列、风险检测两格在 AI 风险页；
/// 进界面自动开始实时测（本机 IP 每 60 秒静默刷新 + 连通 44 站自动循环），
/// 自动检测失败不弹框、只写内联状态；全球延迟每站 3 轮 GET Range 取最快、超时 6 秒。
/// 检测页主显示是三个概率 + 一句话结论 + 适用场景四项；旧版 100 分评分圆环只作小尺寸 legacy 展示。
/// </summary>
public sealed class MainForm : Form
{
    // 配色（与 iOS / 网页版一致）：走当前调色板，主题切换时所有引用自动跟随。
    // 深色 = 参考图样式（默认）；浅色见 ThemeSettings.cs；跟随系统读 Windows 注册表。
    private static ThemePalette Palette = ThemePalette.Dark;
    private static Color BgColor => Palette.Background;
    private static Color CardColor => Palette.Card;
    private static Color CardBorder => Palette.CardBorder;
    private static Color DimText => Palette.DimText;
    private static readonly Color AlertColor = Color.FromArgb(0xFF, 0x9A, 0x3D);
    private static readonly Color OkColor = Color.FromArgb(0x33, 0xD9, 0x8C);
    private static readonly Color WarnColor = Color.FromArgb(0xFF, 0xBF, 0x40);
    private static readonly Color BadColor = Color.FromArgb(0xFF, 0x4D, 0x59);

    private const int ContentWidth = 560;

    private readonly ApiService _api = new();
    private readonly HistoryStore _history = new();
    private readonly ConnectivityChecker _connectivity = new();
    private readonly AIRiskChecker _aiRisk = new();
    private readonly DeepQueryChecker _deep = new();
    private IPReport? _current;
    private SourceBreakdown? _breakdown;
    private CancellationTokenSource? _connCts;
    private CancellationTokenSource? _aiCts;
    private CancellationTokenSource? _deepCts;
    private bool _checking;
    private int _connRound;
    private bool _connLoopOn;
    private readonly System.Windows.Forms.Timer _liveTimer = new() { Interval = 60000 };

    // 主题（深色 / 浅色 / 跟随系统，默认深色，存 %APPDATA%/IPPurity/settings.json）
    private AppTheme _theme = AppTheme.Dark;
    private readonly ComboBox _cmbTheme = new();

    // Hero 大卡（与 iOS 首页 hero 对应）：地区 + 可达大数字 + 实时/完成徽标
    private TabControl _tabs = null!;
    private readonly Panel _pnlHero = new();
    private readonly Label _lblHeroLocation = new();
    private readonly Label _lblHeroBig = new();
    private readonly Label _lblHeroBadge = new();

    // 顶部搜索区
    private readonly TextBox _txtIp = new();
    private readonly GradientButton _btnCheck = new() { Text = "检测该 IP" };
    private readonly Button _btnMyIp = new() { Text = "本机 IP" };
    private readonly Label _lblStatus = new();

    // 检测页
    private readonly Panel _pnlEmpty = new();
    private readonly Panel _pnlResult = new();
    private readonly Label _lblIp = new();
    private readonly Button _btnCopy = new() { Text = "复制" };
    private readonly Panel _pnlProbs = new();
    private readonly Panel[] _probBars = new Panel[3];
    private readonly Label[] _probValues = new Label[3];
    private readonly Label _lblVerdict = new();
    private readonly Label _lblLevelLine = new();
    private readonly Panel _pnlAdvice = new();
    private readonly Label _lblAdvice = new();
    private readonly Panel _pnlScenarios = new();
    private readonly Panel _pnlLegacy = new();
    private readonly ScoreRingControl _ring = new();
    private readonly TableLayoutPanel _tiles = new();
    private readonly Label _lblMeta = new();
    private readonly Panel _pnlHistory = new();
    private readonly FlowLayoutPanel _historyList = new();
    private readonly System.Windows.Forms.Timer _copyTimer = new() { Interval = 1500 };

    // 连通页
    private readonly GradientButton _btnRunConn = new() { Text = "开始持续监测" };
    private readonly GradientButton _btnRunLatency = new() { Text = "测全球延迟" };
    private readonly Label _lblConnSummary = new();
    private readonly Dictionary<ProbeRegion, Label> _lblGroupStats = new();
    private readonly Dictionary<string, Label> _platformChips = new();
    private readonly Dictionary<string, Label> _latencyChips = new();

    // AI 风险页
    private readonly GradientButton _btnRunAi = new() { Text = "开始检测" };
    private AiServiceUi _claudeUi = null!;
    private AiServiceUi _gptUi = null!;

    // 深度页
    private readonly GradientButton _btnRunDeep = new() { Text = "开始深度检测" };
    private readonly Label[,] _cmpLabels = new Label[6, 3];
    private readonly Dictionary<string, Label> _portChips = new();
    private readonly Dictionary<string, Label> _dnsblLabels = new();
    private Label _lblResolverIp = new();
    private Label _lblResolverGeo = new();
    private Label _lblDnsConsistent = new();
    private Label _lblDnsVerdict = new();
    private readonly Dictionary<string, Label> _stunLabels = new();
    private Label _lblStunVerdict = new();
    private Label _lblCfIp = new();
    private Label _lblCfColo = new();
    private Label _lblCfWarp = new();
    private Label _lblCfTls = new();
    private Label _lblRdapCidr = new();
    private Label _lblRdapOrg = new();
    private Label _lblRdapAbuse = new();
    private Label _lblRdapCountry = new();
    private readonly Label _lblVpn = new();
    private readonly Label _lblProxy = new();
    private readonly Label _lblTraffic = new();

    private sealed class AiServiceUi
    {
        public required Label ScoreLabel { get; init; }
        public required Label AdviceLabel { get; init; }
        public required Dictionary<string, Label> EndpointLabels { get; init; }
    }

    public MainForm()
    {
        Text = "IP 纯度 v2.0";
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(640, 940);
        MinimumSize = new Size(600, 600);
        _theme = ThemeSettings.Load();
        Palette = ThemeSettings.EffectivePalette(_theme);
        BackColor = BgColor;
        ForeColor = Palette.Text;
        Font = new Font("Microsoft YaHei", 10);

        _connectivity.Changed += () => SafeInvoke(RefreshConnectivity);
        _aiRisk.Changed += () => SafeInvoke(RefreshAiRisk);
        _deep.Changed += () => SafeInvoke(RefreshDeep);

        BuildUi();
        RefreshConnectivity();
        RefreshAiRisk();
        RefreshDeep();

        _copyTimer.Tick += (_, _) =>
        {
            _btnCopy.Text = "复制";
            _copyTimer.Stop();
        };
        // 本机 IP 每 60 秒静默刷新；输了指定 IP 就持续测它（与 iOS startLiveIP 一致）。
        // 失败保留上次结果、不弹错，下次循环再重试。
        _liveTimer.Tick += async (_, _) =>
        {
            if (_checking)
            {
                return;
            }
            await CheckAsync(_current?.Ip, silent: true).ConfigureAwait(true);
        };
        FormClosing += (_, _) =>
        {
            _connLoopOn = false;
            _liveTimer.Stop();
            _connCts?.Cancel();
            _aiCts?.Cancel();
            _deepCts?.Cancel();
        };
        Load += async (_, _) =>
        {
            // 进界面就自动开始实时测（与 iOS 一致）：本机 IP 自动检测（静默，失败不弹窗）
            // + 连通 44 站自动循环，hero 的 X/44 从打开起就是实时数字
            await CheckAsync(null, silent: true).ConfigureAwait(true);
            _liveTimer.Start();
            await RunConnectivityLoopAsync().ConfigureAwait(true);
        };
    }

    /// <summary>服务在后台线程触发 Changed 时，把刷新 Marshal 到 UI 线程。</summary>
    private void SafeInvoke(Action action)
    {
        if (IsDisposed || !IsHandleCreated)
        {
            return;
        }
        try
        {
            BeginInvoke(action);
        }
        catch (ObjectDisposedException)
        {
            // 窗口已关，忽略
        }
    }

    // MARK: - 界面搭建
    private void BuildUi()
    {
        // ---- 顶部：标题 + 搜索卡（Dock Top，四个 Tab 共用）----
        var top = new Panel
        {
            Dock = DockStyle.Top,
            Height = 224,
            BackColor = BgColor,
            Padding = new Padding(24, 14, 24, 0)
        };
        // 注意：先加 Fill 的 TabControl、后加 Top 的顶栏，Dock 布局才正确
        // （Controls.Add 的顺序决定 Dock 占位顺序）

        var title = new Label
        {
            Text = "IP 纯度",
            Font = new Font("Microsoft YaHei", 26, FontStyle.Bold),
            ForeColor = Palette.Text,
            AutoSize = true,
            Location = new Point(24, 10)
        };
        top.Controls.Add(title);
        var sub = new Label
        {
            Text = "IP PURITY CHECK · v2.0",
            Font = new Font("Microsoft YaHei", 9, FontStyle.Bold),
            ForeColor = DimText,
            AutoSize = true,
            Location = new Point(27, 52)
        };
        top.Controls.Add(sub);

        // 主题切换：深色 / 浅色 / 跟随系统（默认深色，选了存本地、下次打开沿用）
        _cmbTheme.DropDownStyle = ComboBoxStyle.DropDownList;
        _cmbTheme.Font = new Font("Microsoft YaHei", 10);
        _cmbTheme.Items.AddRange(new object[] { "深色", "浅色", "跟随系统" });
        _cmbTheme.SelectedIndex = _theme switch
        {
            AppTheme.Light => 1,
            AppTheme.System => 2,
            _ => 0
        };
        _cmbTheme.SetBounds(470, 12, 140, 28);
        _cmbTheme.SelectedIndexChanged += (_, _) =>
        {
            _theme = _cmbTheme.SelectedIndex switch
            {
                1 => AppTheme.Light,
                2 => AppTheme.System,
                _ => AppTheme.Dark
            };
            ThemeSettings.Save(_theme);
            Palette = ThemeSettings.EffectivePalette(_theme);
            ThemeApplier.Apply(this, Palette);
        };
        top.Controls.Add(_cmbTheme);

        var searchCard = new Panel
        {
            Size = new Size(592, 118),
            BackColor = CardColor,
            Location = new Point(24, 78)
        };
        top.Controls.Add(searchCard);
        _txtIp.PlaceholderText = "输入 IP 地址，例如 8.8.8.8";
        _txtIp.Font = new Font("Microsoft YaHei", 12);
        _txtIp.BackColor = Palette.Surface;
        _txtIp.ForeColor = Palette.Text;
        _txtIp.BorderStyle = BorderStyle.FixedSingle;
        _txtIp.SetBounds(14, 14, 564, 34);
        _txtIp.KeyDown += async (_, e) =>
        {
            if (e.KeyCode == Keys.Enter)
            {
                e.SuppressKeyPress = true;
                await CheckAsync(_txtIp.Text);
            }
        };
        searchCard.Controls.Add(_txtIp);

        _btnCheck.SetBounds(14, 60, 274, 44);
        _btnCheck.Click += async (_, _) => await CheckAsync(_txtIp.Text);
        searchCard.Controls.Add(_btnCheck);

        _btnMyIp.SetBounds(304, 60, 274, 44);
        _btnMyIp.FlatStyle = FlatStyle.Flat;
        _btnMyIp.FlatAppearance.BorderColor = CardBorder;
        _btnMyIp.BackColor = Palette.ButtonBackground;
        _btnMyIp.ForeColor = Palette.Text;
        _btnMyIp.Font = new Font("Microsoft YaHei", 11, FontStyle.Bold);
        _btnMyIp.Cursor = Cursors.Hand;
        _btnMyIp.Click += async (_, _) => await CheckAsync(null);
        searchCard.Controls.Add(_btnMyIp);

        _lblStatus.AutoSize = true;
        _lblStatus.ForeColor = DimText;
        _lblStatus.Location = new Point(27, 202);
        top.Controls.Add(_lblStatus);

        // ---- TabControl（Dock Fill）----
        _tabs = new TabControl
        {
            Dock = DockStyle.Fill,
            Font = new Font("Microsoft YaHei", 10),
            BackColor = BgColor
        };
        var tabs = _tabs;
        Controls.Add(tabs);
        Controls.Add(top);

        var tabDetect = new TabPage("检测") { BackColor = BgColor };
        var tabConn = new TabPage("连通") { BackColor = BgColor };
        var tabAi = new TabPage("AI 风险") { BackColor = BgColor };
        var tabDeep = new TabPage("深度") { BackColor = BgColor };
        tabs.TabPages.Add(tabDetect);
        tabs.TabPages.Add(tabConn);
        tabs.TabPages.Add(tabAi);
        tabs.TabPages.Add(tabDeep);

        BuildDetectTab(tabDetect);
        BuildConnectivityTab(tabConn);
        BuildAiTab(tabAi);
        BuildDeepTab(tabDeep);
    }

    private static FlowLayoutPanel TabFlow()
    {
        return new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            FlowDirection = FlowDirection.TopDown,
            WrapContents = false,
            AutoScroll = true,
            Padding = new Padding(20, 12, 20, 24),
            BackColor = BgColor
        };
    }

    private static Label SectionTitle(string text)
    {
        return new Label
        {
            Text = text,
            Font = new Font("Microsoft YaHei", 12, FontStyle.Bold),
            ForeColor = Palette.Text,
            AutoSize = true,
            Margin = new Padding(3, 12, 3, 6)
        };
    }

    private static Panel CardPanel(int height)
    {
        return new Panel
        {
            Size = new Size(ContentWidth, height),
            BackColor = CardColor,
            Margin = new Padding(0, 0, 0, 12)
        };
    }

    /// <summary>键值行：标题 + 值，返回可更新的值 Label。</summary>
    private static Label KvRow(Control parent, string title)
    {
        var row = new Panel
        {
            Size = new Size(ContentWidth, 30),
            BackColor = CardColor,
            Margin = new Padding(0, 0, 0, 4)
        };
        var t = new Label
        {
            Text = title,
            Font = new Font("Microsoft YaHei", 10),
            ForeColor = DimText,
            AutoSize = true,
            Location = new Point(12, 6)
        };
        row.Controls.Add(t);
        var v = new Label
        {
            Font = new Font("Microsoft YaHei", 10, FontStyle.Bold),
            ForeColor = Palette.Text,
            AutoSize = false,
            Location = new Point(190, 5),
            Size = new Size(358, 20)
        };
        row.Controls.Add(v);
        parent.Controls.Add(row);
        return v;
    }

    private static Label ChipLabel(string text)
    {
        return new Label
        {
            Text = text,
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            BackColor = Palette.TileBackground,
            AutoSize = false,
            Size = new Size(180, 30),
            TextAlign = ContentAlignment.MiddleLeft,
            Padding = new Padding(8, 0, 0, 0),
            Margin = new Padding(3)
        };
    }

    // MARK: - 检测页
    private void BuildDetectTab(TabPage tab)
    {
        var flow = TabFlow();
        tab.Controls.Add(flow);

        // 空状态
        _pnlEmpty.Size = new Size(ContentWidth, 80);
        _pnlEmpty.BackColor = CardColor;
        var emptyLabel = new Label
        {
            Text = "点「本机 IP」开始检测，或输入任意 IP 查询",
            ForeColor = DimText,
            AutoSize = true,
            Location = new Point(14, 30)
        };
        _pnlEmpty.Controls.Add(emptyLabel);
        flow.Controls.Add(_pnlEmpty);

        // Hero 大卡（与 iOS 首页 hero 对应）：地区 + 地球 + 可达大数字 + 实时/完成徽标
        // 点一下进连通页；没开始测时显示“—/44 · 未开始”
        _pnlHero.Size = new Size(ContentWidth, 110);
        _pnlHero.BackColor = CardColor;
        _pnlHero.Cursor = Cursors.Hand;
        _lblHeroLocation.AutoSize = true;
        _lblHeroLocation.Font = new Font("Microsoft YaHei", 11, FontStyle.Bold);
        _lblHeroLocation.ForeColor = DimText;
        _lblHeroLocation.Location = new Point(76, 12);
        _pnlHero.Controls.Add(_lblHeroLocation);
        _lblHeroBig.AutoSize = true;
        _lblHeroBig.Font = new Font("Consolas", 26, FontStyle.Bold);
        _lblHeroBig.ForeColor = Palette.Text;
        _lblHeroBig.Location = new Point(76, 38);
        _lblHeroBig.Text = "—/44 可达";
        _pnlHero.Controls.Add(_lblHeroBig);
        _lblHeroBadge.AutoSize = true;
        _lblHeroBadge.Font = new Font("Microsoft YaHei", 10, FontStyle.Bold);
        _lblHeroBadge.ForeColor = OkColor;
        _lblHeroBadge.Location = new Point(420, 44);
        _lblHeroBadge.Text = "未开始";
        _pnlHero.Controls.Add(_lblHeroBadge);
        var heroEarth = new Label
        {
            Text = "🌍",
            Font = new Font("Segoe UI Emoji", 28),
            AutoSize = true,
            Location = new Point(14, 28)
        };
        _pnlHero.Controls.Add(heroEarth);
        _pnlHero.Click += (_, _) => _tabs.SelectedIndex = 1;
        foreach (Control c in _pnlHero.Controls)
        {
            c.Click += (_, _) => _tabs.SelectedIndex = 1;
        }
        flow.Controls.Add(_pnlHero);

        // 当前 IP
        _pnlResult.Size = new Size(ContentWidth, 70);
        _pnlResult.BackColor = CardColor;
        _pnlResult.Visible = false;
        var lblCurrent = new Label
        {
            Text = "当前 IP",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Location = new Point(14, 10)
        };
        _pnlResult.Controls.Add(lblCurrent);
        _lblIp.Font = new Font("Consolas", 18, FontStyle.Bold);
        _lblIp.ForeColor = Palette.Text;
        _lblIp.AutoSize = true;
        _lblIp.Location = new Point(14, 30);
        _pnlResult.Controls.Add(_lblIp);
        _btnCopy.SetBounds(466, 20, 80, 32);
        _btnCopy.FlatStyle = FlatStyle.Flat;
        _btnCopy.FlatAppearance.BorderColor = CardBorder;
        _btnCopy.BackColor = Palette.ButtonBackground;
        _btnCopy.ForeColor = Palette.Text;
        _btnCopy.Cursor = Cursors.Hand;
        _btnCopy.Click += (_, _) => CopyCurrentIp();
        _pnlResult.Controls.Add(_btnCopy);
        flow.Controls.Add(_pnlResult);

        // 三个概率（主显示）
        _pnlProbs.Size = new Size(ContentWidth, 150);
        _pnlProbs.BackColor = CardColor;
        _pnlProbs.Visible = false;
        var probTitle = new Label
        {
            Text = "概率（估算值，不是实测统计）",
            Font = new Font("Microsoft YaHei", 11, FontStyle.Bold),
            ForeColor = Palette.Text,
            AutoSize = true,
            Location = new Point(14, 10)
        };
        _pnlProbs.Controls.Add(probTitle);
        string[] probNames = { "纯度", "机房", "代理" };
        for (var i = 0; i < 3; i++)
        {
            var y = 42 + i * 34;
            var name = new Label
            {
                Text = probNames[i],
                ForeColor = Palette.Text,
                AutoSize = true,
                Location = new Point(14, y)
            };
            _pnlProbs.Controls.Add(name);
            var barBg = new Panel
            {
                BackColor = Palette.Surface,
                Location = new Point(70, y + 3),
                Size = new Size(400, 16)
            };
            var bar = new Panel
            {
                BackColor = OkColor,
                Location = new Point(0, 0),
                Size = new Size(0, 16)
            };
            barBg.Controls.Add(bar);
            _pnlProbs.Controls.Add(barBg);
            _probBars[i] = bar;
            var value = new Label
            {
                Text = "-",
                Font = new Font("Microsoft YaHei", 10, FontStyle.Bold),
                ForeColor = Palette.Text,
                AutoSize = true,
                Location = new Point(482, y)
            };
            _pnlProbs.Controls.Add(value);
            _probValues[i] = value;
        }
        flow.Controls.Add(_pnlProbs);

        // 一句话结论 + 等级
        _lblVerdict.Font = new Font("Microsoft YaHei", 12, FontStyle.Bold);
        _lblVerdict.ForeColor = Palette.Text;
        _lblVerdict.AutoSize = true;
        _lblVerdict.Visible = false;
        _lblVerdict.Margin = new Padding(3, 2, 3, 2);
        flow.Controls.Add(_lblVerdict);
        _lblLevelLine.AutoSize = true;
        _lblLevelLine.ForeColor = DimText;
        _lblLevelLine.Font = new Font("Microsoft YaHei", 9, FontStyle.Bold);
        _lblLevelLine.Visible = false;
        _lblLevelLine.Margin = new Padding(3, 0, 3, 6);
        flow.Controls.Add(_lblLevelLine);

        // 建议卡片
        _pnlAdvice.Size = new Size(ContentWidth, 64);
        _pnlAdvice.BackColor = CardColor;
        _pnlAdvice.Visible = false;
        _lblAdvice.SetBounds(14, 10, 532, 44);
        _lblAdvice.ForeColor = Palette.Text;
        _lblAdvice.AutoSize = false;
        _pnlAdvice.Controls.Add(_lblAdvice);
        flow.Controls.Add(_pnlAdvice);

        // 适用场景
        _pnlScenarios.Size = new Size(ContentWidth, 100);
        _pnlScenarios.BackColor = CardColor;
        _pnlScenarios.Visible = false;
        flow.Controls.Add(_pnlScenarios);

        // 旧版评分圆环：小尺寸 legacy 展示
        _pnlLegacy.Size = new Size(ContentWidth, 190);
        _pnlLegacy.BackColor = BgColor;
        _pnlLegacy.Visible = false;
        _ring.Size = new Size(150, 150);
        _ring.Location = new Point((ContentWidth - 150) / 2, 0);
        _pnlLegacy.Controls.Add(_ring);
        var legacyCap = new Label
        {
            Text = "旧版 100 分起扣评分（仅供参考），当前结论以三个概率为准",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Location = new Point(60, 158)
        };
        _pnlLegacy.Controls.Add(legacyCap);
        flow.Controls.Add(_pnlLegacy);

        // 详情卡片：3 列 × 3 行（与 iOS 首页 IP 信息三列对应）
        _tiles.ColumnCount = 3;
        _tiles.RowCount = 3;
        _tiles.Size = new Size(ContentWidth, 300);
        _tiles.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 33.33f));
        _tiles.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 33.33f));
        _tiles.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 33.34f));
        for (var i = 0; i < 3; i++)
        {
            _tiles.RowStyles.Add(new RowStyle(SizeType.Percent, 33.33f));
        }
        _tiles.Visible = false;
        flow.Controls.Add(_tiles);

        _lblMeta.AutoSize = true;
        _lblMeta.ForeColor = DimText;
        _lblMeta.Font = new Font("Microsoft YaHei", 9);
        _lblMeta.Visible = false;
        _lblMeta.Margin = new Padding(3, 6, 3, 6);
        flow.Controls.Add(_lblMeta);

        // 历史记录卡片
        _pnlHistory.Size = new Size(ContentWidth, 300);
        _pnlHistory.BackColor = CardColor;
        _pnlHistory.Visible = false;
        var histTitle = new Label
        {
            Text = "检测历史",
            Font = new Font("Microsoft YaHei", 12, FontStyle.Bold),
            ForeColor = Palette.Text,
            AutoSize = true,
            Location = new Point(14, 12)
        };
        _pnlHistory.Controls.Add(histTitle);
        var btnClear = new Button
        {
            Text = "清空",
            FlatStyle = FlatStyle.Flat,
            ForeColor = DimText,
            BackColor = Color.Transparent,
            Size = new Size(60, 28),
            Location = new Point(486, 10),
            Cursor = Cursors.Hand
        };
        btnClear.FlatAppearance.BorderSize = 0;
        btnClear.Click += (_, _) =>
        {
            _history.Clear();
            RefreshHistory();
        };
        _pnlHistory.Controls.Add(btnClear);
        _historyList.SetBounds(14, 46, 532, 240);
        _historyList.FlowDirection = FlowDirection.TopDown;
        _historyList.WrapContents = false;
        _historyList.AutoScroll = true;
        _historyList.BackColor = CardColor;
        _pnlHistory.Controls.Add(_historyList);
        flow.Controls.Add(_pnlHistory);

        // 页脚
        var footer = new Label
        {
            Text = "概率为估算值，仅供参考。\r\nIPPurity · Windows 版 v2.0\r\n本项目为乐何原创，仅供学习交流使用，禁止商业用途。\r\n使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Margin = new Padding(3, 14, 3, 0)
        };
        flow.Controls.Add(footer);
    }

    // MARK: - 连通页
    private void BuildConnectivityTab(TabPage tab)
    {
        var flow = TabFlow();
        tab.Controls.Add(flow);

        var btnRow = new Panel { Size = new Size(ContentWidth, 48), BackColor = BgColor };
        _btnRunConn.SetBounds(0, 0, 200, 44);
        _btnRunConn.Click += async (_, _) => await RunConnectivityAsync();
        btnRow.Controls.Add(_btnRunConn);
        _btnRunLatency.SetBounds(212, 0, 200, 44);
        _btnRunLatency.Click += async (_, _) => await RunLatencyAsync();
        btnRow.Controls.Add(_btnRunLatency);
        flow.Controls.Add(btnRow);

        _lblConnSummary.AutoSize = true;
        _lblConnSummary.ForeColor = DimText;
        _lblConnSummary.Margin = new Padding(3, 2, 3, 6);
        flow.Controls.Add(_lblConnSummary);

        // 每组：标题行（可达数与平均延迟实时更新）+ 站点 chips
        foreach (var region in Enum.GetValues<ProbeRegion>())
        {
            var stats = new Label
            {
                Text = $"{region.DisplayName()}  0/0 可达",
                Font = new Font("Microsoft YaHei", 12, FontStyle.Bold),
                ForeColor = Palette.Text,
                AutoSize = true,
                Margin = new Padding(3, 12, 3, 6)
            };
            _lblGroupStats[region] = stats;
            flow.Controls.Add(stats);
            var chips = new FlowLayoutPanel
            {
                Size = new Size(ContentWidth, 100),
                AutoSize = true,
                BackColor = BgColor,
                Margin = new Padding(0, 0, 0, 4)
            };
            foreach (var p in _connectivity.PlatformsIn(region))
            {
                var chip = ChipLabel(p.Name);
                _platformChips[p.Id] = chip;
                chips.Controls.Add(chip);
            }
            flow.Controls.Add(chips);
        }

        // 全球延迟（HTTP 请求耗时，含 DNS 与建连；每站 3 轮 GET Range 取最快）
        flow.Controls.Add(SectionTitle("全球延迟 · HTTP 请求耗时（含 DNS 与建连），每站 3 轮取最快"));
        var latencyFlow = new FlowLayoutPanel
        {
            Size = new Size(ContentWidth, 200),
            AutoSize = true,
            BackColor = BgColor
        };
        foreach (var t in _connectivity.LatencyTargets)
        {
            var chip = ChipLabel($"{t.Name}（{t.Region}）");
            chip.Size = new Size(272, 30);
            _latencyChips[t.Name] = chip;
            latencyFlow.Controls.Add(chip);
        }
        flow.Controls.Add(latencyFlow);

        var note = new Label
        {
            Text = "每站测 3 轮取中位数；延迟着色：≤150ms 绿、151–350ms 琥珀、>350ms 红。",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Margin = new Padding(3, 14, 3, 0)
        };
        flow.Controls.Add(note);
    }

    // MARK: - AI 风险页
    private void BuildAiTab(TabPage tab)
    {
        var flow = TabFlow();
        tab.Controls.Add(flow);

        _btnRunAi.SetBounds(0, 0, 200, 44);
        _btnRunAi.Click += async (_, _) => await RunAiRiskAsync();
        flow.Controls.Add(_btnRunAi);

        var note = new Label
        {
            Text = "分数为本机评估分（由纯度概率推导），不是 Claude / OpenAI 的官方分数。",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Margin = new Padding(3, 10, 3, 6)
        };
        flow.Controls.Add(note);

        _claudeUi = BuildAiServicePanel(flow, "Claude", new[] { "Claude", "Anthropic" });
        _gptUi = BuildAiServicePanel(flow, "GPT", new[] { "ChatGPT", "OpenAI API", "Codex", "GitHub Copilot" });
    }

    private AiServiceUi BuildAiServicePanel(FlowLayoutPanel flow, string serviceName, string[] endpointNames)
    {
        flow.Controls.Add(SectionTitle(serviceName));
        var panel = CardPanel(40 + endpointNames.Length * 32 + 64);
        flow.Controls.Add(panel);
        var endpointLabels = new Dictionary<string, Label>();
        var y = 12;
        foreach (var name in endpointNames)
        {
            var lbl = new Label
            {
                Text = name,
                ForeColor = DimText,
                AutoSize = true,
                Location = new Point(14, y)
            };
            panel.Controls.Add(lbl);
            endpointLabels[name] = lbl;
            y += 32;
        }
        var scoreLabel = new Label
        {
            Text = "评估分：-",
            Font = new Font("Microsoft YaHei", 11, FontStyle.Bold),
            ForeColor = Palette.Text,
            AutoSize = true,
            Location = new Point(14, y)
        };
        panel.Controls.Add(scoreLabel);
        y += 30;
        var adviceLabel = new Label
        {
            Text = "尚未检测",
            ForeColor = DimText,
            AutoSize = false,
            Location = new Point(14, y),
            Size = new Size(532, 28)
        };
        panel.Controls.Add(adviceLabel);
        return new AiServiceUi
        {
            ScoreLabel = scoreLabel,
            AdviceLabel = adviceLabel,
            EndpointLabels = endpointLabels
        };
    }

    // MARK: - 深度页
    private void BuildDeepTab(TabPage tab)
    {
        var flow = TabFlow();
        tab.Controls.Add(flow);

        _btnRunDeep.SetBounds(0, 0, 240, 44);
        _btnRunDeep.Click += async (_, _) => await RunDeepAsync();
        flow.Controls.Add(_btnRunDeep);

        var note = new Label
        {
            Text = "每一项都是本机实测或公开免费接口返回的真实数据；做不出的显示“暂不支持”，不编数。",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Margin = new Padding(3, 10, 3, 6)
        };
        flow.Controls.Add(note);

        // 多源比对
        flow.Controls.Add(SectionTitle("多源比对"));
        var cmp = new TableLayoutPanel
        {
            ColumnCount = 4,
            RowCount = 7,
            Size = new Size(ContentWidth, 7 * 28),
            BackColor = CardColor,
            Margin = new Padding(0, 0, 0, 12)
        };
        cmp.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 80));
        cmp.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 33.33f));
        cmp.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 33.33f));
        cmp.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 33.33f));
        for (var i = 0; i < 7; i++)
        {
            cmp.RowStyles.Add(new RowStyle(SizeType.Absolute, 28));
        }
        string[] headers = { "字段", "ipwho.is", "ip-api.com", "ipinfo.io" };
        for (var c = 0; c < 4; c++)
        {
            cmp.Controls.Add(new Label
            {
                Text = headers[c],
                Font = new Font("Microsoft YaHei", 9, FontStyle.Bold),
                ForeColor = DimText,
                AutoSize = false,
                Dock = DockStyle.Fill,
                TextAlign = ContentAlignment.MiddleLeft,
                Padding = new Padding(8, 0, 0, 0)
            }, c, 0);
        }
        string[] fields = { "国家", "地区", "城市", "ASN", "运营商", "经纬度" };
        for (var r = 0; r < 6; r++)
        {
            cmp.Controls.Add(new Label
            {
                Text = fields[r],
                Font = new Font("Microsoft YaHei", 9),
                ForeColor = DimText,
                AutoSize = false,
                Dock = DockStyle.Fill,
                TextAlign = ContentAlignment.MiddleLeft,
                Padding = new Padding(8, 0, 0, 0)
            }, 0, r + 1);
            for (var c = 0; c < 3; c++)
            {
                var v = new Label
                {
                    Text = "-",
                    Font = new Font("Microsoft YaHei", 9),
                    ForeColor = Palette.Text,
                    AutoSize = false,
                    Dock = DockStyle.Fill,
                    TextAlign = ContentAlignment.MiddleLeft,
                    Padding = new Padding(8, 0, 0, 0)
                };
                _cmpLabels[r, c] = v;
                cmp.Controls.Add(v, c + 1, r + 1);
            }
        }
        flow.Controls.Add(cmp);

        // 人机流量
        flow.Controls.Add(SectionTitle("人机流量（启发式判断）"));
        _lblTraffic.Text = "尚未检测";
        _lblTraffic.ForeColor = DimText;
        _lblTraffic.AutoSize = true;
        _lblTraffic.Margin = new Padding(3, 0, 3, 2);
        flow.Controls.Add(_lblTraffic);
        var trafficNote = new Label
        {
            Text = "启发式判断：机房/代理出口常被用于自动化流量，住宅出口更像真人使用，仅供参考。",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Margin = new Padding(3, 0, 3, 6)
        };
        flow.Controls.Add(trafficNote);

        // VPN / 代理配置
        flow.Controls.Add(SectionTitle("本机 VPN / 代理配置"));
        _lblVpn.Text = "VPN 隧道接口：尚未检测";
        _lblProxy.Text = "系统代理：尚未检测";
        foreach (var lbl in new[] { _lblVpn, _lblProxy })
        {
            lbl.ForeColor = DimText;
            lbl.AutoSize = true;
            lbl.Margin = new Padding(3, 0, 3, 2);
            flow.Controls.Add(lbl);
        }

        // 端口
        flow.Controls.Add(SectionTitle("出站端口"));
        var portFlow = new FlowLayoutPanel
        {
            Size = new Size(ContentWidth, 200),
            AutoSize = true,
            BackColor = BgColor
        };
        foreach (var p in _deep.Ports)
        {
            var chip = ChipLabel($"{p.Label} :{p.Port}");
            _portChips[$"{p.Host}:{p.Port}"] = chip;
            portFlow.Controls.Add(chip);
        }
        flow.Controls.Add(portFlow);

        // DNSBL
        flow.Controls.Add(SectionTitle("黑名单（DNSBL）"));
        _lblDnsblLabels["zen.spamhaus.org"] = KvRow(flow, "Spamhaus ZEN");
        _lblDnsblLabels["bl.spamcop.net"] = KvRow(flow, "SpamCop");
        _lblDnsblLabels["cbl.abuseat.org"] = KvRow(flow, "Abuseat CBL");
        _lblDnsblLabels["dnsbl.dronebl.org"] = KvRow(flow, "DroneBL");

        // DNS 泄露
        flow.Controls.Add(SectionTitle("DNS 泄露"));
        _lblResolverIp = KvRow(flow, "解析器出口 IP");
        _lblResolverGeo = KvRow(flow, "解析器地区");
        _lblDnsConsistent = KvRow(flow, "系统解析 vs DoH");
        _lblDnsVerdict = KvRow(flow, "泄露结论");

        // STUN / WebRTC
        flow.Controls.Add(SectionTitle("STUN / WebRTC UDP 出口"));
        foreach (var s in _deep.StunResults)
        {
            var lbl = KvRow(flow, s.Server);
            _stunLabels[s.Server] = lbl;
        }
        _lblStunVerdict = KvRow(flow, "出口一致性");

        // Cloudflare
        flow.Controls.Add(SectionTitle("Cloudflare"));
        _lblCfIp = KvRow(flow, "出口 IP");
        _lblCfColo = KvRow(flow, "接入节点");
        _lblCfWarp = KvRow(flow, "WARP");
        _lblCfTls = KvRow(flow, "TLS / HTTP");

        // RDAP
        flow.Controls.Add(SectionTitle("RDAP 注册信息"));
        _lblRdapCidr = KvRow(flow, "网段");
        _lblRdapOrg = KvRow(flow, "注册机构");
        _lblRdapAbuse = KvRow(flow, "滥用举报邮箱");
        _lblRdapCountry = KvRow(flow, "注册国家");
    }

    // MARK: - 查询（async/await，不卡界面）
    // silent=true 是自动检测 / 60 秒静默刷新：不弹 MessageBox、不闪加载态，
    // 失败只在状态栏写一行内联提示、保留上次结果（与 iOS“自动检测永不弹阻塞弹窗”一致）；
    // 手动点查仍弹框报错。
    private async Task CheckAsync(string? ip, bool silent = false)
    {
        if (_checking)
        {
            return;
        }
        var target = (ip ?? string.Empty).Trim();
        if (target.Length > 0 && !ApiService.IsValidIP(target))
        {
            if (!silent)
            {
                MessageBox.Show("IP 地址格式不正确", "查询失败",
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            return;
        }

        _checking = true;
        if (!silent)
        {
            SetLoading(true);
        }
        try
        {
            // 查本机 IP 时三个接口都不带 IP 参数（传 null）
            var report = await _api.FetchReportAsync(
                string.IsNullOrEmpty(target) ? null : target).ConfigureAwait(true);
            _current = report;
            _breakdown = _api.LastSourceBreakdown;
            _history.Add(report);
            _deep.BuildComparison(_breakdown);
            _deep.BuildTraffic(report);
            Render(report);
            RefreshHistory();
            _lblStatus.Text = string.Empty;
        }
        catch (Exception ex)
        {
            if (silent)
            {
                // 自动检测失败：不弹窗、不清上次结果，只写内联状态，下次 60 秒循环再重试
                _lblStatus.Text = "自动检测失败，正在重试…（" + ex.Message + "）";
            }
            else
            {
                MessageBox.Show("查询失败：" + ex.Message, "查询失败",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
        finally
        {
            _checking = false;
            if (!silent)
            {
                SetLoading(false);
            }
        }
    }

    private void SetLoading(bool loading)
    {
        _btnCheck.Enabled = !loading;
        _btnMyIp.Enabled = !loading;
        _txtIp.Enabled = !loading;
        _lblStatus.Text = loading ? "正在查询 IP 信息…" : string.Empty;
        Cursor = loading ? Cursors.WaitCursor : Cursors.Default;
    }

    // MARK: - 渲染检测结果
    private void Render(IPReport report)
    {
        _pnlEmpty.Visible = false;
        _pnlResult.Visible = true;
        _pnlProbs.Visible = true;
        _lblVerdict.Visible = true;
        _lblLevelLine.Visible = true;
        _pnlAdvice.Visible = true;
        _pnlScenarios.Visible = true;
        _pnlLegacy.Visible = true;
        _tiles.Visible = true;
        _lblMeta.Visible = true;

        _lblIp.Text = report.Ip;
        _lblHeroLocation.Text = string.IsNullOrEmpty(report.LocationText) ? "—" : report.LocationText;

        // 三个概率条
        var probs = new[] { report.PurityProbability, report.HostingProbability, report.ProxyProbability };
        for (var i = 0; i < 3; i++)
        {
            _probBars[i].Width = (int)(400 * probs[i] / 100.0);
            _probValues[i].Text = probs[i] + "%";
        }
        _probBars[0].BackColor = report.Level.Color();
        _probBars[1].BackColor = report.HostingProbability >= 80 ? BadColor
            : report.HostingProbability >= 30 ? WarnColor : OkColor;
        _probBars[2].BackColor = report.ProxyProbability >= 80 ? BadColor : OkColor;

        _lblVerdict.Text = report.Verdict;
        _lblLevelLine.Text = $"等级：{report.Level.DisplayName()}（纯度 {report.PurityProbability}%）   " +
                             "纯净 ≥85 · 良好 60–84 · 一般 30–59 · 较差 8–29 · 污染 <8";
        _lblLevelLine.ForeColor = report.Level.Color();
        _lblAdvice.Text = report.Level.Advice();

        // 适用场景
        _pnlScenarios.Controls.Clear();
        var scenTitle = new Label
        {
            Text = "适用场景",
            Font = new Font("Microsoft YaHei", 11, FontStyle.Bold),
            ForeColor = Palette.Text,
            AutoSize = true,
            Location = new Point(14, 10)
        };
        _pnlScenarios.Controls.Add(scenTitle);
        var y = 36;
        foreach (var s in report.Scenarios)
        {
            var name = new Label
            {
                Text = s.Name,
                ForeColor = Palette.Text,
                AutoSize = true,
                Location = new Point(14, y)
            };
            _pnlScenarios.Controls.Add(name);
            var status = new Label
            {
                Text = s.Status.DisplayName(),
                Font = new Font("Microsoft YaHei", 10, FontStyle.Bold),
                ForeColor = s.Status.Color(),
                AutoSize = true,
                Location = new Point(130, y)
            };
            _pnlScenarios.Controls.Add(status);
            var reason = new Label
            {
                Text = s.Reason,
                ForeColor = DimText,
                AutoSize = true,
                Location = new Point(200, y)
            };
            _pnlScenarios.Controls.Add(reason);
            y += 26;
        }
        _pnlScenarios.Height = y + 10;

        // 旧版评分圆环（小尺寸 legacy 展示）
        _ring.LevelColor = report.Level.Color();
        _ring.LevelName = report.Level.DisplayName();
        _ring.Score = report.Score;

        // 详情卡片（8 项）
        _tiles.Controls.Clear();
        var tiles = new (string Title, string Value, bool Alert)[]
        {
            ("位置", report.LocationText, false),
            ("运营商", report.Isp, false),
            ("ASN", report.Asn, false),
            ("IP 类型", report.IpTypeText, false),
            ("代理 / VPN", report.IsProxy ? "是" : "否", report.IsProxy),
            ("机房 IP", report.IsHosting ? "是" : "否", report.IsHosting),
            ("时区", report.Timezone, false),
            ("经纬度", report.CoordinateText, false)
        };
        for (var i = 0; i < tiles.Length; i++)
        {
            _tiles.Controls.Add(CreateTile(tiles[i].Title, tiles[i].Value, tiles[i].Alert), i % 3, i / 3);
        }

        _lblMeta.Text = $"检测时间：{report.CheckedAt:yyyy-MM-dd HH:mm}  ·  数据：ipwho.is + ip-api.com + ipinfo.io";
    }

    private static Panel CreateTile(string title, string value, bool alert)
    {
        var panel = new Panel
        {
            BackColor = alert ? Palette.TileAlertBackground : Palette.TileBackground,
            Dock = DockStyle.Fill,
            Margin = new Padding(4)
        };
        var titleLabel = new Label
        {
            Text = title,
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Location = new Point(12, 10)
        };
        panel.Controls.Add(titleLabel);
        var valueLabel = new Label
        {
            Text = value,
            Font = new Font("Microsoft YaHei", 11, FontStyle.Bold),
            ForeColor = alert ? AlertColor : Palette.Text,
            AutoSize = false
        };
        valueLabel.SetBounds(12, 34, 150, 40);
        panel.Controls.Add(valueLabel);
        return panel;
    }

    // MARK: - 连通 / AI / 深度检测
    // 持续监测：点一次开始，测完一轮（44 站 + 全球延迟）自动循环接着测，数字持续更新；
    // 再点一次停下。进界面时自动开始（Load 里调 RunConnectivityLoopAsync）。
    private async Task RunConnectivityLoopAsync()
    {
        if (_connLoopOn)
        {
            return;
        }
        _connLoopOn = true;
        _btnRunConn.Text = "停止监测";
        try
        {
            while (_connLoopOn)
            {
                _connCts?.Cancel();
                _connCts = new CancellationTokenSource();
                _connRound++;
                RefreshConnectivity();
                try
                {
                    await _connectivity.RunAllAsync(_connCts.Token).ConfigureAwait(true);
                    await _connectivity.RunLatencyAsync(_connCts.Token).ConfigureAwait(true);
                }
                catch (OperationCanceledException)
                {
                    // 取消不报错
                }
                RefreshConnectivity();
                if (!_connLoopOn)
                {
                    break;
                }
                try
                {
                    await Task.Delay(TimeSpan.FromSeconds(2), _connCts.Token).ConfigureAwait(true);
                }
                catch (OperationCanceledException)
                {
                    break;
                }
            }
        }
        finally
        {
            _connLoopOn = false;
            _btnRunConn.Text = "开始持续监测";
            RefreshConnectivity();
        }
    }

    private async Task RunConnectivityAsync()
    {
        if (_connLoopOn)
        {
            // 正在循环监测：点按钮停下
            _connLoopOn = false;
            _connCts?.Cancel();
            return;
        }
        await RunConnectivityLoopAsync().ConfigureAwait(true);
    }

    private async Task RunLatencyAsync()
    {
        _connCts?.Cancel();
        _connCts = new CancellationTokenSource();
        _btnRunConn.Enabled = false;
        _btnRunLatency.Enabled = false;
        try
        {
            await _connectivity.RunLatencyAsync(_connCts.Token).ConfigureAwait(true);
        }
        catch (OperationCanceledException)
        {
        }
        finally
        {
            _btnRunConn.Enabled = true;
            _btnRunLatency.Enabled = true;
        }
    }

    private async Task RunAiRiskAsync()
    {
        _aiCts?.Cancel();
        _aiCts = new CancellationTokenSource();
        _btnRunAi.Enabled = false;
        try
        {
            await _aiRisk.RunAllAsync(_current, _aiCts.Token).ConfigureAwait(true);
        }
        catch (OperationCanceledException)
        {
        }
        finally
        {
            _btnRunAi.Enabled = true;
        }
    }

    private async Task RunDeepAsync()
    {
        _deepCts?.Cancel();
        _deepCts = new CancellationTokenSource();
        _btnRunDeep.Enabled = false;
        try
        {
            await _deep.RunAllAsync(_current, _breakdown, _deepCts.Token).ConfigureAwait(true);
        }
        catch (OperationCanceledException)
        {
        }
        finally
        {
            _btnRunDeep.Enabled = true;
        }
    }

    // MARK: - 连通页刷新（分组可达数与平均延迟实时更新）
    private void RefreshConnectivity()
    {
        _lblConnSummary.Text = $"共 {_connectivity.TotalCount} 站 · 已测 {_connectivity.Platforms.Count(p => p.Status.IsDone())} · 可达 {_connectivity.TotalReachable}";
        foreach (var region in Enum.GetValues<ProbeRegion>())
        {
            var (reachable, total, avg) = _connectivity.StatsFor(region);
            if (_lblGroupStats.TryGetValue(region, out var stats))
            {
                stats.Text = $"{region.DisplayName()}  {reachable}/{total} 可达" +
                             (avg.HasValue ? $" · 平均 {avg.Value}ms" : " · 平均 --");
            }
        }
        foreach (var p in _connectivity.Platforms)
        {
            if (!_platformChips.TryGetValue(p.Id, out var chip))
            {
                continue;
            }
            chip.Text = p.Status switch
            {
                ProbeStatus.Pending => p.Name,
                ProbeStatus.Testing => $"{p.Name} {new string('●', p.FinishedRounds)}{new string('○', 3 - p.FinishedRounds)}",
                _ => p.MedianMs.HasValue ? $"{p.Name} {p.MedianMs.Value}ms" : $"{p.Name} {p.Status.DisplayName()}"
            };
            chip.ForeColor = p.Status switch
            {
                ProbeStatus.Ok => OkColor,
                ProbeStatus.Restricted => WarnColor,
                ProbeStatus.Timeout or ProbeStatus.Failed => BadColor,
                ProbeStatus.Testing => Palette.Text,
                _ => DimText
            };
        }
        foreach (var t in _connectivity.LatencyTargets)
        {
            if (!_latencyChips.TryGetValue(t.Name, out var chip))
            {
                continue;
            }
            chip.Text = t.Status switch
            {
                ProbeStatus.Pending => $"{t.Name}（{t.Region}）",
                ProbeStatus.Testing => $"{t.Name}（{t.Region}） 测速中…",
                _ => t.LatencyMs.HasValue
                    ? $"{t.Name}（{t.Region}） {t.LatencyMs.Value}ms · {LatencyGrade.GradeFor(t.LatencyMs.Value)}"
                    : $"{t.Name}（{t.Region}） {t.Status.DisplayName()}"
            };
            chip.ForeColor = t.LatencyMs.HasValue ? LatencyGrade.ColorFor(t.LatencyMs.Value) : DimText;
        }
        RefreshHero();
    }

    /// <summary>Hero 大卡：可达大数字 + 实时/完成徽标（与 iOS 首页 hero 一致）。</summary>
    private void RefreshHero()
    {
        var total = _connectivity.TotalCount;
        var reachable = _connectivity.TotalReachable;
        _lblHeroBig.Text = _connectivity.Started ? $"{reachable}/{total} 可达" : "—/44 可达";
        if (_connLoopOn && _connectivity.IsRunning)
        {
            _lblHeroBadge.Text = $"实时检测中 · 第 {_connRound} 轮";
            _lblHeroBadge.ForeColor = WarnColor;
        }
        else if (_connectivity.Started)
        {
            _lblHeroBadge.Text = "✓ 测试完成";
            _lblHeroBadge.ForeColor = OkColor;
        }
        else
        {
            _lblHeroBadge.Text = "未开始";
            _lblHeroBadge.ForeColor = DimText;
        }
    }

    // MARK: - AI 风险页刷新
    private void RefreshAiRisk()
    {
        RefreshAiService(_aiRisk.Claude, _claudeUi);
        RefreshAiService(_aiRisk.Gpt, _gptUi);
    }

    private static void RefreshAiService(AIRiskAssessment? assessment, AiServiceUi ui)
    {
        if (assessment is null)
        {
            return;
        }
        foreach (var e in assessment.Endpoints)
        {
            if (!ui.EndpointLabels.TryGetValue(e.Name, out var lbl))
            {
                continue;
            }
            lbl.Text = e.Status switch
            {
                ProbeStatus.Pending => e.Name,
                ProbeStatus.Testing => $"{e.Name}  检测中…",
                _ => e.LatencyMs.HasValue
                    ? $"{e.Name}  {e.LatencyMs.Value}ms{(e.Challenged ? " · 人机验证拦截" : "")}"
                    : $"{e.Name}  {e.Status.DisplayName()}"
            };
            lbl.ForeColor = e.Status switch
            {
                ProbeStatus.Ok => e.Challenged ? WarnColor : OkColor,
                ProbeStatus.Restricted => WarnColor,
                ProbeStatus.Timeout or ProbeStatus.Failed => BadColor,
                ProbeStatus.Testing => Palette.Text,
                _ => DimText
            };
        }
        ui.ScoreLabel.Text = assessment.Score.HasValue
            ? $"评估分：{assessment.Score.Value} 分 · {assessment.Level.DisplayName()}（本机评估分）"
            : $"评估分：无法评估 · {assessment.Level.DisplayName()}";
        ui.ScoreLabel.ForeColor = assessment.Level.Color();
        ui.AdviceLabel.Text = assessment.Advice;
    }

    // MARK: - 深度页刷新
    private void RefreshDeep()
    {
        // 多源比对
        string[] fields = { "国家", "地区", "城市", "ASN", "运营商", "经纬度" };
        for (var r = 0; r < 6; r++)
        {
            var row = _deep.Comparison.FirstOrDefault(c => c.Field == fields[r]);
            if (row is null)
            {
                continue;
            }
            var values = new[] { row.WhoValue, row.ApiValue, row.InfoValue };
            for (var c = 0; c < 3; c++)
            {
                _cmpLabels[r, c].Text = values[c];
                _cmpLabels[r, c].ForeColor = row.Match ? Palette.Text : WarnColor;
            }
        }

        // 人机流量
        if (_deep.Traffic.HasValue)
        {
            _lblTraffic.Text = _deep.Traffic.Value.DisplayName() + "（启发式判断，仅供参考）";
            _lblTraffic.ForeColor = Palette.Text;
        }

        // VPN / 代理
        _lblVpn.Text = "VPN 隧道接口：" + (_deep.VpnActive ? "检测到（网卡名含 VPN/TAP/WireGuard 等）" : "未检测到");
        _lblVpn.ForeColor = _deep.VpnActive ? WarnColor : Palette.Text;
        _lblProxy.Text = "系统代理：" + (_deep.ProxyOn ? "已配置" : "未配置");
        _lblProxy.ForeColor = _deep.ProxyOn ? WarnColor : Palette.Text;

        // 端口
        foreach (var p in _deep.Ports)
        {
            if (!_portChips.TryGetValue($"{p.Host}:{p.Port}", out var chip))
            {
                continue;
            }
            chip.Text = p.Status switch
            {
                ProbeStatus.Pending => $"{p.Label} :{p.Port}",
                ProbeStatus.Testing => $"{p.Label} :{p.Port} 测速中…",
                _ => p.LatencyMs.HasValue
                    ? $"{p.Label} :{p.Port} 通 {p.LatencyMs.Value}ms"
                    : $"{p.Label} :{p.Port} {p.Status.DisplayName()}"
            };
            chip.ForeColor = p.Status switch
            {
                ProbeStatus.Ok => OkColor,
                ProbeStatus.Timeout or ProbeStatus.Failed => BadColor,
                ProbeStatus.Testing => Palette.Text,
                _ => DimText
            };
        }

        // DNSBL
        foreach (var d in _deep.Dnsbl)
        {
            if (!_dnsblLabels.TryGetValue(d.Zone, out var lbl))
            {
                continue;
            }
            if (!_deep.DnsblChecked)
            {
                lbl.Text = "-";
                lbl.ForeColor = DimText;
                continue;
            }
            lbl.Text = d.Result switch
            {
                NetworkProbes.DnsblResult.Listed => "已列入黑名单",
                NetworkProbes.DnsblResult.Clean => "未列入",
                _ => "查询失败"
            };
            lbl.ForeColor = d.Result switch
            {
                NetworkProbes.DnsblResult.Listed => BadColor,
                NetworkProbes.DnsblResult.Clean => OkColor,
                _ => DimText
            };
        }

        // DNS 泄露
        _lblResolverIp.Text = _deep.ResolverIP ?? (_deep.DnsChecked ? "查不到" : "-");
        _lblResolverGeo.Text = _deep.ResolverGeo ?? (_deep.DnsChecked ? "查不到" : "-");
        _lblDnsConsistent.Text = _deep.DnsConsistent switch
        {
            true => "一致",
            false => "不一致（可能分流）",
            null => _deep.DnsChecked ? "查不到" : "-"
        };
        _lblDnsConsistent.ForeColor = _deep.DnsConsistent switch
        {
            true => OkColor,
            false => WarnColor,
            null => DimText
        };
        var verdict = _deep.DnsLeakVerdict(_current?.Country);
        _lblDnsVerdict.Text = verdict switch
        {
            DnsLeakVerdict.Match => "解析器与出口同地区，未见泄露",
            DnsLeakVerdict.Mismatch => "解析器与出口不同地区，可能泄露或分流",
            DnsLeakVerdict.Unknown => "查不到，无法判断",
            _ => "-"
        };
        _lblDnsVerdict.ForeColor = verdict switch
        {
            DnsLeakVerdict.Match => OkColor,
            DnsLeakVerdict.Mismatch => WarnColor,
            _ => DimText
        };

        // STUN
        foreach (var s in _deep.StunResults)
        {
            if (!_stunLabels.TryGetValue(s.Server, out var lbl))
            {
                continue;
            }
            lbl.Text = s.Status switch
            {
                ProbeStatus.Pending => "-",
                ProbeStatus.Testing => "检测中…",
                _ => s.MappedIP is not null
                    ? $"{s.MappedIP}{(s.LatencyMs.HasValue ? $" · {s.LatencyMs.Value}ms" : string.Empty)}"
                    : "UDP 不通"
            };
        }
        _lblStunVerdict.Text = _deep.StunVerdict switch
        {
            StunVerdict.Consistent => "UDP 出口与 TCP 出口一致",
            StunVerdict.Mismatch => "UDP 走了不同出口（可能经过代理/VPN）",
            StunVerdict.Unreachable => "UDP 不通，无法判断",
            _ => "-"
        };
        _lblStunVerdict.ForeColor = _deep.StunVerdict switch
        {
            StunVerdict.Consistent => OkColor,
            StunVerdict.Mismatch => WarnColor,
            _ => DimText
        };

        // Cloudflare
        var cf = _deep.Cloudflare;
        _lblCfIp.Text = cf?.Ip ?? (_deep.CloudflareChecked ? "查不到" : "-");
        _lblCfColo.Text = cf is null ? (_deep.CloudflareChecked ? "查不到" : "-") : $"{cf.Colo}（{cf.ColoCity} · {cf.Loc}）";
        _lblCfWarp.Text = cf?.Warp ?? (_deep.CloudflareChecked ? "查不到" : "-");
        _lblCfTls.Text = cf is null ? (_deep.CloudflareChecked ? "查不到" : "-") : $"TLS {cf.TlsVersion} / HTTP {cf.HttpVersion}" + (cf.LatencyMs.HasValue ? $" · {cf.LatencyMs.Value}ms" : string.Empty);

        // RDAP
        var rdap = _deep.Rdap;
        _lblRdapCidr.Text = rdap?.Cidr ?? (_deep.RdapChecked ? "查不到" : "-");
        _lblRdapOrg.Text = rdap?.OrgName ?? (_deep.RdapChecked ? "查不到" : "-");
        _lblRdapAbuse.Text = rdap?.AbuseEmail ?? (_deep.RdapChecked ? "无" : "-");
        _lblRdapCountry.Text = rdap?.Country ?? (_deep.RdapChecked ? "查不到" : "-");
    }

    // MARK: - 历史记录
    private void RefreshHistory()
    {
        var list = _history.Load();
        _historyList.Controls.Clear();
        _pnlHistory.Visible = list.Count > 0;
        if (list.Count == 0)
        {
            return;
        }
        // 内容高度随条数调整（最多约 5 条可见，其余滚动）
        _pnlHistory.Height = 46 + Math.Min(list.Count, 6) * 36 + 14;
        _historyList.Height = Math.Min(list.Count, 6) * 36;

        foreach (var item in list)
        {
            var ip = item.Ip;
            var btn = new Button
            {
                Text = $"{ip}    {item.Level.DisplayName()}    纯度 {item.PurityProbability}%  ›",
                Font = new Font("Consolas", 10),
                ForeColor = Palette.Text,
                BackColor = Color.Transparent,
                FlatStyle = FlatStyle.Flat,
                TextAlign = ContentAlignment.MiddleLeft,
                Size = new Size(516, 32),
                Margin = new Padding(0, 1, 0, 1),
                Cursor = Cursors.Hand
            };
            btn.FlatAppearance.BorderSize = 0;
            btn.Click += async (_, _) => await CheckAsync(ip);
            _historyList.Controls.Add(btn);
        }
    }

    // MARK: - 复制
    private void CopyCurrentIp()
    {
        if (_current is null)
        {
            return;
        }
        try
        {
            Clipboard.SetText(_current.Ip);
            _btnCopy.Text = "已复制";
            _copyTimer.Start();
        }
        catch (Exception ex)
        {
            MessageBox.Show("复制失败：" + ex.Message, "复制",
                MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }
}
