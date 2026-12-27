using System.Runtime.InteropServices;
using LocalAiWorkbench.Core;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Windows.Graphics;

namespace LocalAiWorkbench.App;

public sealed partial class MainWindow : Window
{
    // The default size in DIPs (device-independent pixels). Windows otherwise sizes a new window in physical pixels, so at
    // 150% the same window measured 948 x 484 DIPs and its fields panel showed 75 DIPs (run 52114270080). At this size the
    // fields panel shows about 130 DIPs at 100% and 150%, and Results, Settings and the status line stay inside the window.
    private const int DefaultWidthDip = 960;
    private const int DefaultHeightDip = 660;
    private CancellationTokenSource? operation;
    private bool startedInFirstField;
    public MainWindow()
    {
        InitializeComponent();
        SizeToDefault();
        Foundry.UsageStatistics.Bind(ShareUsageToggle);
        Closed += (_, _) => operation?.Cancel();
        // Keyboard users start in the first field, not on the unnamed window root. Focus is set once, when the field
        // is loaded or the window is first activated, whichever comes first with a field ready to take it.
        Before.Loaded += (_, _) => FocusFirstField();
        Activated += (_, _) => FocusFirstField();
    }

    private void FocusFirstField()
    {
        if (startedInFirstField) return;
        startedInFirstField = Before.Focus(FocusState.Programmatic);
    }

    // Sets the default size, scaled to the window's DPI, and centers the window in the work area. The size is clamped to the
    // work area, so a small screen still opens the window fully visible (with less room for the fields).
    private void SizeToDefault()
    {
        WindowId id = AppWindow.Id;
        uint dpi = GetDpiForWindow(Win32Interop.GetWindowFromWindowId(id));
        double scale = (dpi == 0 ? 96 : dpi) / 96.0;
        RectInt32 work = DisplayArea.GetFromWindowId(id, DisplayAreaFallback.Primary).WorkArea;
        int width = Math.Min((int)Math.Round(DefaultWidthDip * scale), work.Width);
        int height = Math.Min((int)Math.Round(DefaultHeightDip * scale), work.Height);
        AppWindow.Resize(new SizeInt32(width, height));
        AppWindow.Move(new PointInt32(work.X + (work.Width - width) / 2, work.Y + (work.Height - height) / 2));
    }

    [DllImport("user32.dll", ExactSpelling = true)]
    private static extern uint GetDpiForWindow(nint window);

    private void CancelClicked(object sender, RoutedEventArgs e) => operation?.Cancel();

    private async void RunClicked(object sender, RoutedEventArgs e)
    {
        if (operation is not null) return;
        using var token = new CancellationTokenSource();
        operation = token;
        // Run stays enabled: a disabled button loses keyboard focus, and Tab would then start from the results.
        Cancel.IsEnabled = true;
        Output.Text = "";
        Status.Text = "Working locally...";
        try
        {
            string before = Before.Text, after = After.Text;
            var result = await Task.Run(() => ClauseDiff.Compare(before, after, token.Token), token.Token);
            token.Token.ThrowIfCancellationRequested();
            Output.Text = ClauseDiff.Report(result).Replace("\n", Environment.NewLine, StringComparison.Ordinal);
            int material = result.Count(c => c.Material);
            Status.Text = $"{material} material changes, each cited in both versions. Clauses are paired by wording, so moved or renumbered clauses are not reported as changes. Not a legal conclusion.";
        }
        catch (OperationCanceledException) { Status.Text = "Cancelled. No result claimed."; }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException or InvalidOperationException or NotSupportedException)
        { Status.Text = "Unable to complete: " + ex.Message; }
        finally
        {
            operation = null;
            Cancel.IsEnabled = false;
        }
    }
}
