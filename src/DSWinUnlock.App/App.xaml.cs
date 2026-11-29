using System.Windows;
using DSWinUnlock.Windows;

namespace DSWinUnlock.App;

public partial class App : Application
{
    protected override async void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        if (e.Args.Length == 0)
        {
            MainWindow = new MainWindow();
            MainWindow.Show();
            return;
        }

        if (e.Args is not (["--enable-service"] or ["--disable-service"]))
        {
            Shutdown(2);
            return;
        }

        ShutdownMode = ShutdownMode.OnExplicitShutdown;
        var enabled = e.Args[0] == "--enable-service";
        var operation = enabled ? "Attivazione del servizio" : "Disattivazione del servizio";
        var log = new DiagnosticLog(DiagnosticLog.ControlPath);
        try
        {
            await Task.Run(() => WindowsServiceControl.SetEnabled(enabled));
            log.Write($"{operation} completata.");
            Shutdown(0);
        }
        catch (Exception error)
        {
            var detail = error is AggregateException ? error.Message :
                error.InnerException?.Message ?? error.Message;
            log.Write($"{operation} non riuscita. {detail}");
            MessageBox.Show(detail, "DSWinUnlock", MessageBoxButton.OK, MessageBoxImage.Error);
            Shutdown(1);
        }
    }
}
