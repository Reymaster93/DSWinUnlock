using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Threading;
using DSWinUnlock.Windows;
using Microsoft.Win32;

namespace DSWinUnlock.App;

public partial class MainWindow : Window
{
    private const string SetupFileName = "DSWinUnlock-Setup.ps1";
    private const string UninstallModuleName = "DSWinUnlock-Uninstall.psm1";
    private const string InstallerRegistryKey =
        @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DSWinUnlock.Setup_is1";
    private readonly DispatcherTimer refreshTimer = new() { Interval = TimeSpan.FromSeconds(2) };
    private readonly string setupScript = Path.Combine(AppContext.BaseDirectory, SetupFileName);
    private readonly DiagnosticLog operationsLog = new(DiagnosticLog.ApplicationPath, createDirectory: true);
    private LogWindow? logWindow;
    private string? readFailure;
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

    private void ShowLogs(object sender, RoutedEventArgs e)
    {
        if (logWindow is { } existing)
        {
            if (existing.WindowState == WindowState.Minimized)
                existing.WindowState = WindowState.Normal;
            existing.Activate();
            return;
        }

        var window = new LogWindow { Owner = this };
        window.Closed += (_, _) => logWindow = null;
        logWindow = window;
        window.Show();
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

            var hasService = status.State != ServiceRunState.Missing;
            var hasInstallDirectory = Directory.Exists(WindowsServiceControl.InstallPath);
            var hasCache = HasSetupCache();
            var canInstall = !hasService && !hasInstallDirectory && File.Exists(setupScript) &&
                File.Exists(Path.Combine(AppContext.BaseDirectory, "Lab.Dependencies.psd1"));
            var canUninstall = (hasService || hasInstallDirectory || hasCache) && FindUninstallScript() is not null &&
                !IsInstallerRegistered();
            ServiceStatus.Text = status.State switch
            {
                ServiceRunState.Missing when hasInstallDirectory => "Servizio assente · sono presenti file di DSWinUnlock.",
                ServiceRunState.Missing when hasCache => "Non installato · sono presenti file del setup.",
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
            UninstallButton.Visibility = canUninstall ? Visibility.Visible : Visibility.Collapsed;
            EnableButton.Visibility = DisableButton.Visibility = !hasService && (canInstall || canUninstall)
                ? Visibility.Collapsed : Visibility.Visible;
            SetActions(status.CanEnable, status.CanDisable, canInstall, canUninstall);
            readFailure = null;
        }
        catch (Exception error)
        {
            if (!changing)
            {
                var detail = error.InnerException?.Message ?? error.Message;
                ServiceStatus.Text = $"Stato non leggibile · {detail}";
                if (readFailure != detail)
                {
                    operationsLog.Write(ServiceStatus.Text);
                    readFailure = detail;
                }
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

        var path = Path.Combine(DiagnosticLog.ServiceDirectory, "status.txt");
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

    private static bool HasSetupCache()
    {
        var cache = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "DSWinUnlock-LabCache");
        return File.Exists(Path.Combine(cache, "dependencies.json")) ||
            File.Exists(Path.Combine(cache, "reboot-needed.txt")) ||
            (Directory.Exists(cache) && Directory.EnumerateFiles(cache, "DS4Windows_*.zip").Any());
    }

    private string? FindUninstallScript()
    {
        var installedScript = Path.Combine(WindowsServiceControl.InstallPath, SetupFileName);
        if (File.Exists(installedScript) && File.Exists(Path.Combine(WindowsServiceControl.InstallPath, UninstallModuleName)))
            return installedScript;

        return File.Exists(setupScript) && File.Exists(Path.Combine(AppContext.BaseDirectory, UninstallModuleName))
            ? setupScript : null;
    }

    private static bool IsInstallerRegistered()
    {
        using var key = Registry.LocalMachine.OpenSubKey(InstallerRegistryKey);
        return key?.GetValue("UninstallString") is string { Length: > 0 };
    }

    private async void Install(object sender, RoutedEventArgs e)
    {
        if (changing || MessageBox.Show(this,
            "Il setup scarica DS4Windows, HidHide, ViGEmBus e i runtime Microsoft richiesti. Potrebbero servire uno o più riavvii. " +
            "Per accedere a Windows durante l’installazione tieni disponibili tastiera e mouse. Continuare?",
            "Installa DSWinUnlock", MessageBoxButton.YesNo, MessageBoxImage.Information,
            MessageBoxResult.No) != MessageBoxResult.Yes)
            return;

        await RunSetupAsync(setupScript, uninstall: false);
    }

    private async void Uninstall(object sender, RoutedEventArgs e)
    {
        if (changing || IsInstallerRegistered() || FindUninstallScript() is not { } script || MessageBox.Show(this,
            "Verranno rimossi DSWinUnlock, il profilo dedicato e le dipendenze registrate come installate da DSWinUnlock. " +
            "Le dipendenze preesistenti o di origine incerta saranno conservate. Altri programmi potrebbero usare i componenti rimossi. " +
            "Potrebbe servire un riavvio. Tieni disponibili tastiera e mouse per accedere a Windows. Continuare?",
            "Disinstalla DSWinUnlock", MessageBoxButton.YesNo, MessageBoxImage.Warning,
            MessageBoxResult.No) != MessageBoxResult.Yes)
            return;

        await RunSetupAsync(script, uninstall: true);
    }

    private async Task RunSetupAsync(string script, bool uninstall)
    {
        changing = true;
        SetActions(false, false);
        var operation = uninstall ? "Disinstallazione" : "Installazione";
        ActionStatus.Text = $"{operation} in corso…";
        operationsLog.Write(ActionStatus.Text);
        var closeForRemoval = uninstall && Path.TrimEndingDirectorySeparator(AppContext.BaseDirectory)
            .Equals(WindowsServiceControl.InstallPath, StringComparison.OrdinalIgnoreCase);
        var shuttingDown = false;
        try
        {
            var powerShell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
            var start = new ProcessStartInfo(powerShell)
            {
                UseShellExecute = true,
                Verb = "runas",
                WorkingDirectory = Environment.SystemDirectory
            };
            foreach (var argument in new[] { "-NoLogo", "-NoProfile", "-ExecutionPolicy", "RemoteSigned",
                         "-File", script, "-Mode", uninstall ? "Uninstall" : "LabInstall", "-ShowErrors" })
                start.ArgumentList.Add(argument);
            if (closeForRemoval)
            {
                start.ArgumentList.Add("-ShowResult");
                start.ArgumentList.Add("-WaitForProcessId");
                start.ArgumentList.Add(Environment.ProcessId.ToString(System.Globalization.CultureInfo.InvariantCulture));
            }

            using var process = Process.Start(start) ?? throw new InvalidOperationException("Impossibile aprire il setup.");
            if (closeForRemoval)
            {
                shuttingDown = true;
                Application.Current.Shutdown();
                return;
            }

            await process.WaitForExitAsync();
            ActionStatus.Text = (uninstall, process.ExitCode) switch
            {
                (true, 0) => "Disinstallazione completata.",
                (true, 2) => "Disinstallazione completata. Le dipendenze di origine incerta o cambiate sono state conservate.",
                (true, 3010) => "Riavvia Windows, poi riapri DSWinUnlock e premi Disinstalla per completare.",
                (true, _) => "Disinstallazione interrotta. Consulta il messaggio del setup.",
                (false, 0) => "Installazione completata. Premi Attiva per avviare DSWinUnlock.",
                (false, 3010) => "Riavvia Windows, poi riapri questo eseguibile e premi Installa.",
                (false, _) => "Installazione interrotta. Consulta le istruzioni di installazione nel README."
            };
            operationsLog.Write($"{ActionStatus.Text} Codice di uscita {process.ExitCode}.");
        }
        catch (Win32Exception error) when (error.NativeErrorCode == 1223)
        {
            ActionStatus.Text = $"{operation} annullata.";
            operationsLog.Write(ActionStatus.Text);
        }
        catch (Exception error)
        {
            ActionStatus.Text = error.Message;
            operationsLog.Write($"{operation} non riuscita. {error.Message}");
        }
        finally
        {
            if (!shuttingDown)
            {
                changing = false;
                await RefreshAsync();
            }
        }
    }

    private async Task ChangeAsync(bool enable)
    {
        if (changing)
            return;

        changing = true;
        SetActions(false, false);
        var operation = enable ? "Attivazione" : "Disattivazione";
        ActionStatus.Text = $"{operation} in corso…";
        operationsLog.Write(ActionStatus.Text);
        try
        {
            var executable = Path.Combine(WindowsServiceControl.InstallPath, "DSWinUnlock.exe");
            var start = new ProcessStartInfo(executable) { UseShellExecute = true, Verb = "runas" };
            start.ArgumentList.Add(enable ? "--enable-service" : "--disable-service");
            using var process = Process.Start(start) ?? throw new InvalidOperationException("Impossibile aprire il controllo del servizio.");
            await process.WaitForExitAsync();
            ActionStatus.Text = process.ExitCode == 0 ? "" : "Operazione non completata. Apri Log per i dettagli.";
            operationsLog.Write(process.ExitCode == 0
                ? $"{operation} completata."
                : $"{operation} non completata. Codice di uscita {process.ExitCode}.");
        }
        catch (Win32Exception error) when (error.NativeErrorCode == 1223)
        {
            ActionStatus.Text = "Operazione annullata.";
            operationsLog.Write($"{operation} annullata.");
        }
        catch (Exception error)
        {
            ActionStatus.Text = error.Message;
            operationsLog.Write($"{operation} non riuscita. {error.Message}");
        }
        finally
        {
            changing = false;
            await RefreshAsync();
        }
    }

    private void SetActions(bool enable, bool disable, bool install = false, bool uninstall = false)
    {
        InstallButton.IsEnabled = install;
        EnableButton.IsEnabled = enable;
        DisableButton.IsEnabled = disable;
        UninstallButton.IsEnabled = uninstall;
    }
}
