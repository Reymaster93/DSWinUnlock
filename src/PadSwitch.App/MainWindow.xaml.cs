using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using PadSwitch.Core;
using PadSwitch.Windows;

namespace PadSwitch.App;

public partial class MainWindow : Window
{
    private readonly ConsoleSessionReader session = new();
    private readonly WindowsControllerSystem system = new();
    private readonly string setupScript = Path.Combine(AppContext.BaseDirectory, "PadSwitch-Setup.ps1");

    public MainWindow()
    {
        InitializeComponent();
        Loaded += Refresh;
    }

    private async void Refresh(object sender, RoutedEventArgs e)
    {
        await ReadStatusAsync();
    }

    private async Task ReadStatusAsync()
    {
        SetActionButtons(false, false, false);
        RefreshButton.IsEnabled = false;
        SessionStatus.Text = session.Read() switch
        {
            SessionState.Locked => "Bloccata",
            SessionState.Unlocked => "Sbloccata",
            _ => "Indeterminata"
        };
        ManagerStatus.Text = TaskStatus.Text = CloakStatus.Text = "Lettura in corso…";
        try
        {
            var task = DescribeAsync(async () => (await system.ReadTaskStateAsync(CancellationToken.None)) switch
            {
                "Ready" => "Pronta",
                "Running" => "In esecuzione",
                "Queued" => "In coda",
                "Disabled" => "Disabilitata",
                var state => state
            });
            var cloak = DescribeAsync(async () =>
                await system.ReadCloakAsync(CancellationToken.None) ? "Attivo" : "Disattivato");
            TaskStatus.Text = await task;
            CloakStatus.Text = await cloak;
            await ReadManagerControlsAsync();
        }
        finally
        {
            RefreshButton.IsEnabled = true;
        }
    }

    private async Task ReadManagerControlsAsync()
    {
        try
        {
            var (padSwitch, legacy) = await WindowsControllerSystem.ReadManagersAsync(CancellationToken.None);
            var padInstalled = padSwitch != ManagerTaskState.Missing;
            var legacyActive = legacy is ManagerTaskState.Running or ManagerTaskState.Enabled;
            ManagerStatus.Text = (padSwitch, legacyActive) switch
            {
                (ManagerTaskState.Running or ManagerTaskState.Enabled, true) => "Entrambi i Manager risultano abilitati. Verifica la configurazione.",
                (ManagerTaskState.Running, false) => "Attiva · PadSwitch è in esecuzione.",
                (ManagerTaskState.Enabled, false) => "Abilitata · il Manager PadSwitch non è in esecuzione.",
                (ManagerTaskState.Disabled, false) => "Disattivata · il controller resta in modalità nativa.",
                (_, true) => "Gestita da PowerShell. Puoi passare a PadSwitch con Attiva.",
                _ => "Configurazione PowerShell di riferimento non disponibile."
            };

            if (!File.Exists(setupScript))
            {
                ManagerStatus.Text += " I comandi di controllo sono disponibili nel pacchetto Windows estratto.";
                return;
            }

            SetActionButtons(
                (!padInstalled && legacyActive) || (padSwitch == ManagerTaskState.Disabled && legacy == ManagerTaskState.Disabled),
                (padSwitch is ManagerTaskState.Running or ManagerTaskState.Enabled) && legacy == ManagerTaskState.Disabled,
                padInstalled && legacy != ManagerTaskState.Missing);
        }
        catch (Exception error)
        {
            ManagerStatus.Text = $"Stato non leggibile · {error.Message.Split('\n')[0]}";
        }
    }

    private void SetActionButtons(bool enable, bool disable, bool restore)
    {
        EnableButton.IsEnabled = enable;
        DisableButton.IsEnabled = disable;
        RestoreButton.IsEnabled = restore;
    }

    private async void EnableSwitching(object sender, RoutedEventArgs e) =>
        await RunSetupAsync("Activate", "Attivare la commutazione con PadSwitch? Il Manager PowerShell verrà sospeso.");

    private async void DisableSwitching(object sender, RoutedEventArgs e) =>
        await RunSetupAsync("Deactivate", "Disattivare la commutazione? Il controller resterà in modalità nativa. Usa un metodo alternativo per inserire il PIN, se necessario.");

    private async void RestoreLegacy(object sender, RoutedEventArgs e) =>
        await RunSetupAsync("Rollback", "Ripristinare il Manager PowerShell precedente?");

    private async Task RunSetupAsync(string mode, string confirmation)
    {
        if (MessageBox.Show(this, confirmation, "PadSwitch", MessageBoxButton.YesNo,
            MessageBoxImage.Question, MessageBoxResult.No) != MessageBoxResult.Yes)
            return;

        SetActionButtons(false, false, false);
        RefreshButton.IsEnabled = false;
        ActionStatus.Visibility = Visibility.Visible;
        ActionStatus.Text = "In attesa di conferma amministratore e completamento…";
        try
        {
            var start = new ProcessStartInfo(Path.Combine(
                Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"))
            {
                UseShellExecute = true,
                Verb = "runas",
                WindowStyle = ProcessWindowStyle.Hidden
            };
            foreach (var arg in new[] { "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "RemoteSigned",
                "-File", setupScript, "-Mode", mode, "-ShowErrors" })
                start.ArgumentList.Add(arg);

            using var process = Process.Start(start) ?? throw new InvalidOperationException("Avvio della configurazione fallito.");
            await process.WaitForExitAsync();
            ActionStatus.Text = process.ExitCode == 0
                ? "Impostazione aggiornata."
                : $"Operazione non completata (codice {process.ExitCode}). Verifica lo stato qui sotto.";
        }
        catch (Win32Exception error) when (error.NativeErrorCode == 1223)
        {
            ActionStatus.Text = "Operazione annullata.";
        }
        catch (Exception error)
        {
            ActionStatus.Text = error.Message;
        }
        await ReadStatusAsync();
    }

    private static async Task<string> DescribeAsync(Func<Task<string>> read)
    {
        try
        {
            return await read();
        }
        catch (Exception error)
        {
            return $"Non leggibile · {error.Message.Split('\n')[0]}";
        }
    }
}
