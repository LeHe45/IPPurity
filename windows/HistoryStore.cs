using System.Text.Json;

namespace IPPurity;

/// <summary>
/// 检测历史：存 JSON 到 %APPDATA%/IPPurity/history.json，最多 20 条。
/// 与 iOS 版（UserDefaults）和网页版（localStorage）规则一致：同 IP 去重后插到最前面。
/// </summary>
public sealed class HistoryStore
{
    private const int MaxCount = 20;
    private readonly string _filePath;
    private readonly object _lock = new();

    public HistoryStore()
        : this(Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "IPPurity", "history.json"))
    {
    }

    internal HistoryStore(string filePath)
    {
        _filePath = filePath;
    }

    public string FilePath => _filePath;

    public List<IPReport> Load()
    {
        lock (_lock)
        {
            try
            {
                if (!File.Exists(_filePath))
                {
                    return new List<IPReport>();
                }
                var json = File.ReadAllText(_filePath);
                return JsonSerializer.Deserialize<List<IPReport>>(json) ?? new List<IPReport>();
            }
            catch
            {
                // 历史文件损坏时不拖垮主程序，直接当作空历史
                return new List<IPReport>();
            }
        }
    }

    public void Add(IPReport report)
    {
        lock (_lock)
        {
            var list = Load();
            list.RemoveAll(r => string.Equals(r.Ip, report.Ip, StringComparison.Ordinal));
            list.Insert(0, report);
            if (list.Count > MaxCount)
            {
                list = list.Take(MaxCount).ToList();
            }
            Save(list);
        }
    }

    public void Clear()
    {
        lock (_lock)
        {
            Save(new List<IPReport>());
        }
    }

    private void Save(List<IPReport> list)
    {
        try
        {
            var dir = Path.GetDirectoryName(_filePath);
            if (!string.IsNullOrEmpty(dir))
            {
                Directory.CreateDirectory(dir);
            }
            var json = JsonSerializer.Serialize(list, new JsonSerializerOptions { WriteIndented = true });
            File.WriteAllText(_filePath, json);
        }
        catch
        {
            // 历史存不下也不影响本次检测结果展示
        }
    }
}
