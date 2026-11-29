using System.ServiceProcess;
using DSWinUnlock.Windows;

namespace DSWinUnlock.Manager;

internal static class Program
{
    private static int Main(string[] args)
    {
        if (args is ["--restore-native"])
            return RestoreNative();

        if (args is not ["--service"])
            return 2;

        using var service = new UnlockService();
        ServiceBase.Run(service);
        return service.ExitCode;
    }

    private static int RestoreNative()
    {
        try
        {
            var service = WindowsServiceControl.Read();
            if (service.State != ServiceRunState.Missing &&
                (service.State != ServiceRunState.Stopped || !service.Disabled))
                throw new InvalidOperationException("Disattiva il servizio DSWinUnlock prima del ripristino.");

            var stateDirectory = Path.Combine(WindowsServiceControl.InstallPath, "Service");
            new ManagedController(stateDirectory).RestoreNative();
            return 0;
        }
        catch (OperationCanceledException)
        {
            Console.Error.WriteLine("Il ripristino della visibilità del controller ha superato il tempo previsto.");
            return 1;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine($"Ripristino della visibilità del controller incompleto. {error.Message}");
            return 1;
        }
    }
}
