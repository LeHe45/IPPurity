using System.Windows.Forms;

namespace IPPurity;

internal static class Program
{
    /// <summary>应用程序的主入口点。</summary>
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();
        Application.Run(new MainForm());
    }
}
