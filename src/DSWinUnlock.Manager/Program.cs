using System.ServiceProcess;
using DSWinUnlock.Windows;

namespace DSWinUnlock.Manager;

internal static class Program
{
    private static int Main(string[] args)
    {
        if (args is not ["--service"])
            return 2;

        using var service = new UnlockService();
        ServiceBase.Run(service);
        return service.ExitCode;
    }
}
