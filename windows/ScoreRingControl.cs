using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace IPPurity;

/// <summary>
/// 自绘评分圆环：轨道 + 60 格刻度盘 + 等级色进度弧 + 中央分数/等级文字，带 1 秒动画。
/// 对应 iOS 版 ScoreRingView（刻度盘 + 光晕 + 数字滚动）。
/// </summary>
public sealed class ScoreRingControl : Control
{
    private int _score;
    private double _animatedScore;
    private readonly System.Windows.Forms.Timer _timer;

    public ScoreRingControl()
    {
        DoubleBuffered = true;
        Size = new Size(256, 256);
        _timer = new System.Windows.Forms.Timer { Interval = 20 };
        _timer.Tick += OnTimerTick;
    }

    /// <summary>0–100 的纯度评分；赋值后自动播放动画。</summary>
    public int Score
    {
        get => _score;
        set
        {
            _score = Math.Clamp(value, 0, 100);
            _timer.Start();
            Invalidate();
        }
    }

    /// <summary>圆环与等级文字的颜色（由等级决定）。</summary>
    public Color LevelColor { get; set; } = Color.FromArgb(0x33, 0xD9, 0x8C);

    public string LevelName { get; set; } = "纯净";

    private void OnTimerTick(object? sender, EventArgs e)
    {
        // 每 20ms 向目标分数靠近一步，约 1 秒到位
        var diff = _score - _animatedScore;
        if (Math.Abs(diff) < 0.5)
        {
            _animatedScore = _score;
            _timer.Stop();
        }
        else
        {
            _animatedScore += diff * 0.12;
        }
        Invalidate();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;

        var cx = Width / 2f;
        var cy = Height / 2f;
        var radius = Math.Min(Width, Height) / 2f - 28f;
        var lineWidth = 16f;
        var rect = new RectangleF(cx - radius, cy - radius, radius * 2, radius * 2);

        // 刻度盘：60 格，每 5 格一格长刻度
        for (var i = 0; i < 60; i++)
        {
            var isMajor = i % 5 == 0;
            var angle = i * 6.0 * Math.PI / 180.0;
            var outer = radius + 22f;
            var inner = outer - (isMajor ? 10f : 6f);
            var x1 = cx + (float)(Math.Sin(angle) * inner);
            var y1 = cy - (float)(Math.Cos(angle) * inner);
            var x2 = cx + (float)(Math.Sin(angle) * outer);
            var y2 = cy - (float)(Math.Cos(angle) * outer);
            using var tickPen = new Pen(Color.FromArgb(isMajor ? 90 : 30, 255, 255, 255),
                isMajor ? 2f : 1f);
            g.DrawLine(tickPen, x1, y1, x2, y2);
        }

        // 光晕：等级色半透明圆
        using (var glow = new SolidBrush(Color.FromArgb(40, LevelColor)))
        {
            var glowRect = new RectangleF(cx - radius + 15, cy - radius + 15,
                (radius - 15) * 2, (radius - 15) * 2);
            g.FillEllipse(glow, glowRect);
        }

        // 轨道
        using (var trackPen = new Pen(Color.FromArgb(20, 255, 255, 255), lineWidth))
        {
            g.DrawArc(trackPen, rect, 0, 360);
        }

        // 进度弧（从 12 点方向顺时针），带圆角端点
        var progress = (float)(_animatedScore / 100.0);
        if (progress > 0)
        {
            using var arcPen = new Pen(LevelColor, lineWidth)
            {
                StartCap = LineCap.Round,
                EndCap = LineCap.Round
            };
            g.DrawArc(arcPen, rect, -90, 360 * progress);
        }

        // 中央：分数数字
        var scoreText = ((int)Math.Round(_animatedScore)).ToString();
        using (var scoreFont = new Font("Microsoft YaHei", 44, FontStyle.Bold))
        using (var white = new SolidBrush(Color.White))
        {
            var size = g.MeasureString(scoreText, scoreFont);
            g.DrawString(scoreText, scoreFont, white, cx - size.Width / 2, cy - 52);
        }

        // 中央：等级文字（等级色 pill 效果用文字颜色近似）
        using (var levelFont = new Font("Microsoft YaHei", 16, FontStyle.Bold))
        using (var levelBrush = new SolidBrush(LevelColor))
        {
            var size = g.MeasureString(LevelName, levelFont);
            g.DrawString(LevelName, levelFont, levelBrush, cx - size.Width / 2, cy + 8);
        }

        // 中央：小字说明
        using (var capFont = new Font("Microsoft YaHei", 10, FontStyle.Regular))
        using (var dim = new SolidBrush(Color.FromArgb(128, 255, 255, 255)))
        {
            const string cap = "纯度评分 / 100";
            var size = g.MeasureString(cap, capFont);
            g.DrawString(cap, capFont, dim, cx - size.Width / 2, cy + 38);
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            _timer.Dispose();
        }
        base.Dispose(disposing);
    }
}
