using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows;
using DSWinUnlock.Windows;

namespace DSWinUnlock.App;

public partial class LogWindow : Window
{
    private const int MaxLogBytes = 64 * 1024;
    private sealed record LogSource(string Name, string Path);

    public LogWindow()
    {
        InitializeComponent();
        var servicePath = Path.Combine(DiagnosticLog.ServiceDirectory, DiagnosticLog.ServiceFileName);
        SourceBox.ItemsSource = new LogSource[]
        {
            new("Servizio", servicePath),
            new("Servizio precedente", servicePath + ".old"),
            new("Controllo del servizio", DiagnosticLog.ControlPath),
            new("Applicazione", DiagnosticLog.ApplicationPath)
        };
        SourceBox.SelectedIndex = 0;
        SourceBox.SelectionChanged += Refresh;
        Loaded += Refresh;
    }

    private async void Refresh(object sender, RoutedEventArgs e)
    {
        if (!RefreshButton.IsEnabled || SourceBox.SelectedItem is not LogSource source)
            return;

        SourceBox.IsEnabled = RefreshButton.IsEnabled = CopyButton.IsEnabled = false;
        LogText.Clear();
        Status.Text = "Lettura in corso…";
        try
        {
            LogText.Text = await Task.Run(() => ReadRecentText(source.Path));
            Status.Text = string.IsNullOrWhiteSpace(LogText.Text) ? "Il log è vuoto." : "";
            LogText.ScrollToEnd();
            CopyButton.IsEnabled = !string.IsNullOrWhiteSpace(LogText.Text);
        }
        catch (IOException error) when (error is FileNotFoundException or DirectoryNotFoundException)
        {
            Status.Text = "Nessun evento registrato in questo log.";
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Status.Text = $"Impossibile leggere il log. {error.Message}";
        }
        finally
        {
            SourceBox.IsEnabled = RefreshButton.IsEnabled = true;
        }
    }

    private void Copy(object sender, RoutedEventArgs e)
    {
        try
        {
            Clipboard.SetText(LogText.Text);
            Status.Text = "Log copiato.";
        }
        catch (ExternalException)
        {
            Status.Text = "Appunti non disponibili. Riprova.";
        }
    }

    private static string ReadRecentText(string path)
    {
        using var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        var length = file.Length;
        var buffer = new byte[(int)Math.Min(length, MaxLogBytes)];
        var offset = length - buffer.Length;
        file.Position = offset;
        var count = file.ReadAtLeast(buffer, buffer.Length, false);
        if (offset == 0 || count == 0)
            return Encoding.UTF8.GetString(buffer, 0, count).TrimStart('\uFEFF');

        var firstLineBreak = Array.IndexOf(buffer, (byte)'\n', 0, count);
        var start = firstLineBreak >= 0 && firstLineBreak < count - 1 ? firstLineBreak + 1 : 0;
        return "…" + Environment.NewLine + Encoding.UTF8.GetString(buffer, start, count - start);
    }
}
