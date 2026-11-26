using System.ServiceProcess;
using DSWinUnlock.Core;
using DSWinUnlock.Windows;

namespace DSWinUnlock.Manager;

internal sealed class UnlockService : ServiceBase
{
    private readonly string stateFile = Path.Combine(AppContext.BaseDirectory, "status.txt");
    private readonly ManagerLog log = new(Path.Combine(AppContext.BaseDirectory, "service.log"));
    private readonly ManagedController controller = new();
    private CancellationTokenSource? cancellation;
    private Task? loop;
    private string? lastStatus;

    public UnlockService()
    {
        ServiceName = WindowsServiceControl.Name;
        AutoLog = false;
        CanStop = true;
        CanShutdown = true;
    }

    protected override void OnStart(string[] args)
    {
        lastStatus = null;
        try
        {
            controller.CheckEngine();
            Report("Controllo della sessione Windows…");
            StartLoop();
        }
        catch (Exception error)
        {
            Report(error.Message);
            throw;
        }
    }

    protected override void OnStop()
    {
        RequestAdditionalTime(35_000);
        try
        {
            StopLoop();
            Report("Servizio disattivato.");
        }
        catch (Exception error)
        {
            Report($"Arresto incompleto · {error.Message}");
            StartLoop();
            throw;
        }
    }

    protected override void OnShutdown()
    {
        try { StopLoop(); }
        catch (Exception error) { Report(error.Message); }
    }

    private void StartLoop()
    {
        cancellation = new CancellationTokenSource();
        var token = cancellation.Token;
        loop = Task.Run(() => RunAsync(token));
    }

    private async Task RunAsync(CancellationToken token)
    {
        var manager = new ControllerManager(new ConsoleSessionReader(), controller, TimeProvider.System);
        while (!token.IsCancellationRequested)
        {
            Report(await manager.ReconcileAsync(token));
            await Task.Delay(TimeSpan.FromSeconds(1), token);
        }
    }

    private void StopLoop()
    {
        if (cancellation is { } source)
        {
            source.Cancel();
            try { loop?.GetAwaiter().GetResult(); }
            catch (OperationCanceledException) when (source.IsCancellationRequested) { }
            catch (Exception error) { log.Write(error.Message); }
            finally
            {
                source.Dispose();
                cancellation = null;
                loop = null;
            }
        }

        using var deadline = new CancellationTokenSource(TimeSpan.FromSeconds(16));
        controller.RestoreNativeAsync(deadline.Token).GetAwaiter().GetResult();
    }

    private void Report(string status)
    {
        if (status == lastStatus)
            return;
        log.Write(status);
        try
        {
            var temporary = stateFile + ".tmp";
            File.WriteAllText(temporary, status);
            File.Move(temporary, stateFile, overwrite: true);
            lastStatus = status;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            log.Write($"Stato non disponibile: {error.Message}");
        }
    }
}
