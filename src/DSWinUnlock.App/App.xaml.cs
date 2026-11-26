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
        try
        {
            await Task.Run(() => WindowsServiceControl.SetEnabled(e.Args[0] == "--enable-service"));
            Shutdown(0);
        }
        catch (Exception error)
        {
            var detail = error is AggregateException ? error.Message :
                error.InnerException?.Message ?? error.Message;
            MessageBox.Show(detail, "DSWinUnlock", MessageBoxButton.OK, MessageBoxImage.Error);
            Shutdown(1);
        }
    }
}
