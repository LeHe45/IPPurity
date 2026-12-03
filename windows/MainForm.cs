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
/// 单窗口主界面：界面全部用代码搭建，不依赖设计器 .resx。
/// 深色主题：窗口背景 #05070F、卡片 #121829、青→蓝渐变按钮。
/// </summary>
public sealed class MainForm : Form
{
    // 配色（与 iOS / 网页版一致）
    private static readonly Color BgColor = Color.FromArgb(0x05, 0x07, 0x0F);
    private static readonly Color CardColor = Color.FromArgb(0x12, 0x18, 0x29);
    private static readonly Color CardBorder = Color.FromArgb(40, 255, 255, 255);
    private static readonly Color DimText = Color.FromArgb(140, 255, 255, 255);
    private static readonly Color AlertColor = Color.FromArgb(0xFF, 0x9A, 0x3D);

    private readonly ApiService _api = new();
    private readonly HistoryStore _history = new();
    private IPReport? _current;

    private readonly TextBox _txtIp = new();
    private readonly GradientButton _btnCheck = new() { Text = "检测该 IP" };
    private readonly Button _btnMyIp = new() { Text = "本机 IP" };
    private readonly Label _lblStatus = new();
    private readonly Panel _pnlEmpty = new();
    private readonly Panel _pnlResult = new();
    private readonly Label _lblIp = new();
    private readonly Button _btnCopy = new() { Text = "复制" };
    private readonly ScoreRingControl _ring = new();
    private readonly Label _lblLevels = new();
    private readonly Panel _pnlAdvice = new();
    private readonly Label _lblAdvice = new();
    private readonly Panel _pnlDeductions = new();
    private readonly TableLayoutPanel _tiles = new();
    private readonly Label _lblMeta = new();
    private readonly Panel _pnlHistory = new();
    private readonly FlowLayoutPanel _historyList = new();
    private readonly System.Windows.Forms.Timer _copyTimer = new() { Interval = 1500 };

    public MainForm()
    {
        Text = "IP 纯度";
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(600, 920);
        MinimumSize = new Size(560, 600);
        BackColor = BgColor;
        ForeColor = Color.White;
        Font = new Font("Microsoft YaHei", 10);
        AutoScroll = true;

        BuildUi();

        _copyTimer.Tick += (_, _) =>
        {
            _btnCopy.Text = "复制";
            _copyTimer.Stop();
        };
        Load += async (_, _) => await CheckAsync(null);
    }

    // MARK: - 界面搭建
    private void BuildUi()
    {
        var flow = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            FlowDirection = FlowDirection.TopDown,
            WrapContents = false,
            AutoScroll = true,
            Padding = new Padding(24, 16, 24, 24),
            BackColor = BgColor
        };
        Controls.Add(flow);

        // 顶部标题
        var title = new Label
        {
            Text = "IP 纯度",
            Font = new Font("Microsoft YaHei", 26, FontStyle.Bold),
            ForeColor = Color.White,
            AutoSize = true
        };
        flow.Controls.Add(title);
        var sub = new Label
        {
            Text = "IP PURITY CHECK",
            Font = new Font("Microsoft YaHei", 9, FontStyle.Bold),
            ForeColor = DimText,
            AutoSize = true,
            Margin = new Padding(3, 2, 3, 14)
        };
        flow.Controls.Add(sub);

        // 查询卡片
        var searchCard = CardPanel(118);
        _txtIp.PlaceholderText = "输入 IP 地址，例如 8.8.8.8";
        _txtIp.Font = new Font("Microsoft YaHei", 12);
        _txtIp.BackColor = Color.FromArgb(0x1C, 0x24, 0x3A);
        _txtIp.ForeColor = Color.White;
        _txtIp.BorderStyle = BorderStyle.FixedSingle;
        _txtIp.SetBounds(14, 14, 496, 34);
        _txtIp.KeyDown += async (_, e) =>
        {
            if (e.KeyCode == Keys.Enter)
            {
                e.SuppressKeyPress = true;
                await CheckAsync(_txtIp.Text);
            }
        };
        searchCard.Controls.Add(_txtIp);

        _btnCheck.SetBounds(14, 60, 240, 44);
        _btnCheck.Click += async (_, _) => await CheckAsync(_txtIp.Text);
        searchCard.Controls.Add(_btnCheck);

        _btnMyIp.SetBounds(266, 60, 244, 44);
        _btnMyIp.FlatStyle = FlatStyle.Flat;
        _btnMyIp.FlatAppearance.BorderColor = CardBorder;
        _btnMyIp.BackColor = Color.FromArgb(0x1E, 0x26, 0x3D);
        _btnMyIp.ForeColor = Color.White;
        _btnMyIp.Font = new Font("Microsoft YaHei", 11, FontStyle.Bold);
        _btnMyIp.Cursor = Cursors.Hand;
        _btnMyIp.Click += async (_, _) => await CheckAsync(null);
        searchCard.Controls.Add(_btnMyIp);
        flow.Controls.Add(searchCard);

        // 状态 / 加载提示
        _lblStatus.AutoSize = true;
        _lblStatus.ForeColor = DimText;
        _lblStatus.Margin = new Padding(3, 4, 3, 4);
        flow.Controls.Add(_lblStatus);

        // 空状态
        _pnlEmpty.Size = new Size(524, 80);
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

        // 结果区（初始隐藏）
        _pnlResult.Size = new Size(524, 70);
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
        _lblIp.ForeColor = Color.White;
        _lblIp.AutoSize = true;
        _lblIp.Location = new Point(14, 30);
        _pnlResult.Controls.Add(_lblIp);
        _btnCopy.SetBounds(430, 20, 80, 32);
        _btnCopy.FlatStyle = FlatStyle.Flat;
        _btnCopy.FlatAppearance.BorderColor = CardBorder;
        _btnCopy.BackColor = Color.FromArgb(0x1E, 0x26, 0x3D);
        _btnCopy.ForeColor = Color.White;
        _btnCopy.Cursor = Cursors.Hand;
        _btnCopy.Click += (_, _) => CopyCurrentIp();
        _pnlResult.Controls.Add(_btnCopy);
        flow.Controls.Add(_pnlResult);

        // 评分圆环（居中）
        var ringHost = new Panel { Size = new Size(524, 260), BackColor = BgColor };
        _ring.Location = new Point((524 - 256) / 2, 2);
        _ring.Visible = false;
        ringHost.Controls.Add(_ring);
        flow.Controls.Add(ringHost);

        // 五档刻度
        _lblLevels.AutoSize = true;
        _lblLevels.ForeColor = DimText;
        _lblLevels.Font = new Font("Microsoft YaHei", 9, FontStyle.Bold);
        _lblLevels.Visible = false;
        _lblLevels.Margin = new Padding(3, 0, 3, 6);
        flow.Controls.Add(_lblLevels);

        // 建议卡片
        _pnlAdvice.Size = new Size(524, 64);
        _pnlAdvice.BackColor = CardColor;
        _pnlAdvice.Visible = false;
        _lblAdvice.SetBounds(14, 10, 496, 44);
        _lblAdvice.ForeColor = Color.White;
        _lblAdvice.AutoSize = false;
        _pnlAdvice.Controls.Add(_lblAdvice);
        flow.Controls.Add(_pnlAdvice);

        // 扣分明细卡片（有扣分时才显示，内容动态生成）
        _pnlDeductions.Size = new Size(524, 100);
        _pnlDeductions.BackColor = CardColor;
        _pnlDeductions.Visible = false;
        flow.Controls.Add(_pnlDeductions);

        // 详情卡片：2 列 × 4 行
        _tiles.ColumnCount = 2;
        _tiles.RowCount = 4;
        _tiles.Size = new Size(524, 340);
        _tiles.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));
        _tiles.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));
        for (var i = 0; i < 4; i++)
        {
            _tiles.RowStyles.Add(new RowStyle(SizeType.Percent, 25));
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
        _pnlHistory.Size = new Size(524, 300);
        _pnlHistory.BackColor = CardColor;
        _pnlHistory.Visible = false;
        var histTitle = new Label
        {
            Text = "检测历史",
            Font = new Font("Microsoft YaHei", 12, FontStyle.Bold),
            ForeColor = Color.White,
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
            Location = new Point(450, 10),
            Cursor = Cursors.Hand
        };
        btnClear.FlatAppearance.BorderSize = 0;
        btnClear.Click += (_, _) =>
        {
            _history.Clear();
            RefreshHistory();
        };
        _pnlHistory.Controls.Add(btnClear);
        _historyList.SetBounds(14, 46, 496, 240);
        _historyList.FlowDirection = FlowDirection.TopDown;
        _historyList.WrapContents = false;
        _historyList.AutoScroll = true;
        _historyList.BackColor = CardColor;
        _pnlHistory.Controls.Add(_historyList);
        flow.Controls.Add(_pnlHistory);

        // 页脚
        var footer = new Label
        {
            Text = "纯度评分仅供参考：100 起扣，代理 -50、机房 -40、移动 -10\r\nIPPurity · Windows 版 v1.0\r\n本项目为乐何二次开发作品，数据来自 ipwho.is 与 ip-api.com 公开免费接口。\r\n仅供学习交流使用，禁止商业用途；使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。",
            Font = new Font("Microsoft YaHei", 9),
            ForeColor = DimText,
            AutoSize = true,
            Margin = new Padding(3, 14, 3, 0)
        };
        flow.Controls.Add(footer);
    }

    private static Panel CardPanel(int height)
    {
        return new Panel
        {
            Size = new Size(524, height),
            BackColor = CardColor,
            Margin = new Padding(0, 0, 0, 12)
        };
    }

    // MARK: - 查询（async/await，不卡界面）
    private async Task CheckAsync(string? ip)
    {
        var target = (ip ?? string.Empty).Trim();
        if (target.Length > 0 && !ApiService.IsValidIP(target))
        {
            MessageBox.Show("IP 地址格式不正确", "查询失败",
                MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }

        SetLoading(true);
        try
        {
            // 查本机 IP 时两个接口都不带 IP 参数（传 null）
            var report = await _api.FetchReportAsync(
                string.IsNullOrEmpty(target) ? null : target).ConfigureAwait(true);
            _current = report;
            _history.Add(report);
            Render(report);
            RefreshHistory();
        }
        catch (Exception ex)
        {
            MessageBox.Show("查询失败：" + ex.Message, "查询失败",
                MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        finally
        {
            SetLoading(false);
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

    // MARK: - 渲染结果
    private void Render(IPReport report)
    {
        _pnlEmpty.Visible = false;
        _pnlResult.Visible = true;
        _ring.Visible = true;
        _lblLevels.Visible = true;
        _pnlAdvice.Visible = true;
        _tiles.Visible = true;
        _lblMeta.Visible = true;

        _lblIp.Text = report.Ip;
        _ring.LevelColor = report.Level.Color();
        _ring.LevelName = report.Level.DisplayName();
        _ring.Score = report.Score;

        _lblLevels.Text = "纯净 ≥90   ·   良好 70–89   ·   一般 50–69   ·   较差 30–49   ·   污染 <30" +
                          $"   （当前：{report.Level.DisplayName()}）";

        _lblAdvice.Text = report.Level.Advice();

        // 扣分明细
        _pnlDeductions.Controls.Clear();
        if (report.Deductions.Count > 0)
        {
            _pnlDeductions.Visible = true;
            var title = new Label
            {
                Text = "扣分明细",
                Font = new Font("Microsoft YaHei", 11, FontStyle.Bold),
                ForeColor = Color.White,
                AutoSize = true,
                Location = new Point(14, 10)
            };
            _pnlDeductions.Controls.Add(title);
            var y = 36;
            foreach (var (itemTitle, points) in report.Deductions)
            {
                var row = new Label
                {
                    Text = $"⚠  {itemTitle}",
                    ForeColor = Color.White,
                    AutoSize = true,
                    Location = new Point(14, y)
                };
                _pnlDeductions.Controls.Add(row);
                var pts = new Label
                {
                    Text = $"-{points} 分",
                    Font = new Font("Microsoft YaHei", 10, FontStyle.Bold),
                    ForeColor = AlertColor,
                    AutoSize = true,
                    Location = new Point(430, y)
                };
                _pnlDeductions.Controls.Add(pts);
                y += 26;
            }
            _pnlDeductions.Height = y + 10;
        }
        else
        {
            _pnlDeductions.Visible = false;
        }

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
            _tiles.Controls.Add(CreateTile(tiles[i].Title, tiles[i].Value, tiles[i].Alert), i % 2, i / 2);
        }

        _lblMeta.Text = $"检测时间：{report.CheckedAt:yyyy-MM-dd HH:mm}  ·  数据：ipwho.is + ip-api.com";
    }

    private static Panel CreateTile(string title, string value, bool alert)
    {
        var panel = new Panel
        {
            BackColor = alert ? Color.FromArgb(0x2A, 0x1E, 0x12) : Color.FromArgb(0x1A, 0x20, 0x33),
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
            ForeColor = alert ? AlertColor : Color.White,
            AutoSize = false
        };
        valueLabel.SetBounds(12, 34, 220, 40);
        panel.Controls.Add(valueLabel);
        return panel;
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
                Text = $"{ip}    {item.Level.DisplayName()}    {item.Score} 分  ›",
                Font = new Font("Consolas", 10),
                ForeColor = Color.White,
                BackColor = Color.Transparent,
                FlatStyle = FlatStyle.Flat,
                TextAlign = ContentAlignment.MiddleLeft,
                Size = new Size(480, 32),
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
