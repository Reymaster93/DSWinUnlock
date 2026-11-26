using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Threading;
using DSWinUnlock.Windows;

namespace DSWinUnlock.App;

public partial class MainWindow : Window
{
    private readonly DispatcherTimer refreshTimer = new() { Interval = TimeSpan.FromSeconds(2) };
    private bool reading;
    private bool changing;

    public MainWindow()
    {
        InitializeComponent();
        Loaded += async (_, _) =>
        {
            await RefreshAsync();
            refreshTimer.Start();
        };
        refreshTimer.Tick += async (_, _) => await RefreshAsync();
        Closed += (_, _) => refreshTimer.Stop();
    }

    private async Task RefreshAsync()
    {
        if (reading || changing)
            return;

        reading = true;
        try
        {
            var (status, detail) = await Task.Run(ReadDisplayState);
            if (changing)
                return;

            ServiceStatus.Text = status.State switch
            {
                ServiceRunState.Missing => "Non installato · completa l’installazione di DSWinUnlock.",
                ServiceRunState.Running when status.Automatic => "Attivo · si avvia con Windows.",
                ServiceRunState.Running => "Attivo · avvio automatico spento.",
                ServiceRunState.Stopped when status.Disabled => "Disattivato.",
                ServiceRunState.Stopped => "Fermo · puoi avviarlo o disattivarlo.",
                ServiceRunState.Starting => "Avvio in corso…",
                ServiceRunState.Stopping => "Arresto in corso…",
                _ => "Stato temporaneamente non disponibile."
            };
            ServiceDetail.Text = detail;
            ServiceDetail.Visibility = string.IsNullOrWhiteSpace(detail) ? Visibility.Collapsed : Visibility.Visible;
            SetActions(status.CanEnable, status.CanDisable);
        }
        catch (Exception error)
        {
            if (!changing)
            {
                ServiceStatus.Text = $"Stato non leggibile · {error.InnerException?.Message ?? error.Message}";
                ServiceDetail.Visibility = Visibility.Collapsed;
                SetActions(false, false);
            }
        }
        finally
        {
            reading = false;
        }
    }

    private static (ServiceSnapshot Status, string Detail) ReadDisplayState()
    {
        var status = WindowsServiceControl.Read();
        if (status.State is not (ServiceRunState.Running or ServiceRunState.Stopped))
            return (status, "");

        var path = Path.Combine(WindowsServiceControl.InstallPath, "Service", "status.txt");
        try
        {
            using var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            using var text = new StreamReader(file);
            var detail = text.ReadToEnd();
            return (status, detail == "Servizio disattivato." ? "" : detail);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            return (status, "");
        }
    }

    private async void Enable(object sender, RoutedEventArgs e) => await ChangeAsync(true);
    private async void Disable(object sender, RoutedEventArgs e) => await ChangeAsync(false);

    private async Task ChangeAsync(bool enable)
    {
        if (changing)
            return;

        changing = true;
        SetActions(false, false);
        ActionStatus.Text = enable ? "Attivazione in corso…" : "Disattivazione in corso…";
        try
        {
            var executable = Path.Combine(AppContext.BaseDirectory, "DSWinUnlock.exe");
            var start = new ProcessStartInfo(executable) { UseShellExecute = true, Verb = "runas" };
            start.ArgumentList.Add(enable ? "--enable-service" : "--disable-service");
            using var process = Process.Start(start) ?? throw new InvalidOperationException("Impossibile aprire il controllo del servizio.");
            await process.WaitForExitAsync();
            ActionStatus.Text = process.ExitCode == 0 ? "" : "Operazione non completata.";
        }
        catch (Win32Exception error) when (error.NativeErrorCode == 1223)
        {
            ActionStatus.Text = "Operazione annullata.";
        }
        catch (Exception error)
        {
            ActionStatus.Text = error.Message;
        }
        finally
        {
            changing = false;
            await RefreshAsync();
        }
    }

    private void SetActions(bool enable, bool disable)
    {
        EnableButton.IsEnabled = enable;
        DisableButton.IsEnabled = disable;
    }
}
