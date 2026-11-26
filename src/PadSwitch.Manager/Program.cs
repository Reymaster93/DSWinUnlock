using System.Diagnostics;
using PadSwitch.Core;
using PadSwitch.Windows;

namespace PadSwitch.Manager;

internal static class Program
{
    private static int Main(string[] args)
    {
        using var process = Process.GetCurrentProcess();
        if (args is ["--check"])
            return Check(process.SessionId).GetAwaiter().GetResult();

        if (args is not ["--run"])
        {
            Console.WriteLine("PadSwitch.Manager --check | --run");
            Console.WriteLine("--check legge i prerequisiti. --run richiede la Sessione 0.");
            return args.Length == 0 ? 0 : 2;
        }

        if (process.SessionId != 0)
        {
            Console.Error.WriteLine("La modalità operativa richiede la Sessione 0.");
            return 2;
        }

        using var singleInstance = new Mutex(initiallyOwned: false, @"Global\PadSwitch.Manager");
        try
        {
            if (!singleInstance.WaitOne(0))
            {
                Console.Error.WriteLine("PadSwitch Manager è già attivo.");
                return 2;
            }
        }
        catch (AbandonedMutexException)
        {
            // The previous worker exited without releasing the mutex.
        }

        try
        {
            return Run(process.SessionId).GetAwaiter().GetResult();
        }
        finally
        {
            singleInstance.ReleaseMutex();
        }
    }

    private static async Task<int> Check(int processSession)
    {
        using var cancellation = new CancellationTokenSource();
        var system = new WindowsControllerSystem();
        Console.WriteLine($"Sessione processo: {processSession}");
        Console.WriteLine($"Sessione console: {new ConsoleSessionReader().Read()}");
        bool task = await ReportCheckAsync("DS4Windows-Startup", async () =>
        {
            var state = await system.ReadTaskStateAsync(cancellation.Token);
            return state is "Ready" or "Running" or "Queued"
                ? state
                : throw new InvalidOperationException($"Stato {state}");
        });
        bool cloak = await ReportCheckAsync("HidHide", async () =>
            await system.ReadCloakAsync(cancellation.Token) ? "cloak attivo" : "cloak disattivato");
        return task && cloak ? 0 : 1;
    }

    private static async Task<bool> ReportCheckAsync(string label, Func<Task<string>> read)
    {
        try
        {
            Console.WriteLine($"{label}: {await read()}");
            return true;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine($"{label}: {error.Message}");
            return false;
        }
    }

    private static async Task<int> Run(int processSession)
    {
        using var cancellation = new CancellationTokenSource();
        ConsoleCancelEventHandler stop = (_, args) =>
        {
            args.Cancel = true;
            cancellation.Cancel();
        };
        Console.CancelKeyPress += stop;

        var log = new ManagerLog(Path.Combine(AppContext.BaseDirectory, "PadSwitch.Manager.log"));
        try
        {
            log.Write($"Manager avviato. Sessione processo: {processSession}");
            var manager = new ControllerManager(
                new ConsoleSessionReader(),
                new WindowsControllerSystem(requireLegacyInactive: true),
                TimeProvider.System,
                item => log.Write($"{item.Kind}: {item.Detail}"));
            await manager.RunAsync(cancellation.Token);
            return 0;
        }
        catch (OperationCanceledException) when (cancellation.IsCancellationRequested)
        {
            log.Write("Manager arrestato.");
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error.Message);
            return 1;
        }
        finally
        {
            Console.CancelKeyPress -= stop;
        }
    }
}
