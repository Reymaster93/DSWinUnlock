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
    private readonly string setupScript = Path.Combine(AppContext.BaseDirectory, "DSWinUnlock-Setup.ps1");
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

            var canInstall = status.State == ServiceRunState.Missing && File.Exists(setupScript) &&
                File.Exists(Path.Combine(AppContext.BaseDirectory, "Lab.Dependencies.psd1"));
            ServiceStatus.Text = status.State switch
            {
                ServiceRunState.Missing when canInstall => "Non installato.",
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
            InstallButton.Visibility = canInstall ? Visibility.Visible : Visibility.Collapsed;
            EnableButton.Visibility = DisableButton.Visibility = canInstall ? Visibility.Collapsed : Visibility.Visible;
            SetActions(status.CanEnable, status.CanDisable, canInstall);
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

    private async void Install(object sender, RoutedEventArgs e)
    {
        if (changing || MessageBox.Show(this,
            "Il setup scarica DS4Windows, HidHide, ViGEmBus e i runtime Microsoft richiesti. Potrebbero servire uno o più riavvii. " +
            "Per accedere a Windows durante l’installazione tieni disponibili tastiera e mouse. Continuare?",
            "Installa DSWinUnlock", MessageBoxButton.YesNo, MessageBoxImage.Information,
            MessageBoxResult.No) != MessageBoxResult.Yes)
            return;

        changing = true;
        SetActions(false, false);
        ActionStatus.Text = "Installazione in corso…";
        try
        {
            var powerShell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
            var start = new ProcessStartInfo(powerShell) { UseShellExecute = true, Verb = "runas" };
            foreach (var argument in new[] { "-NoLogo", "-NoProfile", "-ExecutionPolicy", "RemoteSigned",
                         "-File", setupScript, "-Mode", "LabInstall", "-ShowErrors" })
                start.ArgumentList.Add(argument);

            using var process = Process.Start(start) ?? throw new InvalidOperationException("Impossibile aprire il setup.");
            await process.WaitForExitAsync();
            ActionStatus.Text = process.ExitCode switch
            {
                0 => "Installazione completata. Premi Attiva per avviare DSWinUnlock.",
                3010 => "Riavvia Windows, poi riapri questo eseguibile e premi Installa.",
                _ => "Installazione interrotta. Consulta le istruzioni di installazione nel README."
            };
        }
        catch (Win32Exception error) when (error.NativeErrorCode == 1223)
        {
            ActionStatus.Text = "Installazione annullata.";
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

    private async Task ChangeAsync(bool enable)
    {
        if (changing)
            return;

        changing = true;
        SetActions(false, false);
        ActionStatus.Text = enable ? "Attivazione in corso…" : "Disattivazione in corso…";
        try
        {
            var executable = Path.Combine(WindowsServiceControl.InstallPath, "DSWinUnlock.exe");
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

    private void SetActions(bool enable, bool disable, bool install = false)
    {
        InstallButton.IsEnabled = install;
        EnableButton.IsEnabled = enable;
        DisableButton.IsEnabled = disable;
    }
}
