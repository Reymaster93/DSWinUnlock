namespace DSWinUnlock.Core;

public enum SessionState { Unknown, Locked, Unlocked, SignIn }

public interface ISessionReader
{
    SessionState Read();
}

public interface IManagedController
{
    Task<bool> EnterPinModeAsync(CancellationToken token);
    Task RestoreNativeAsync(CancellationToken token);
}

public sealed class ControllerManager(ISessionReader session, IManagedController controller, TimeProvider clock)
{
    private SessionState? previous;
    private long lastCheck;
    private string status = "Controllo della sessione Windows…";

    public async Task<string> ReconcileAsync(CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        var state = session.Read();
        if (previous == state && clock.GetElapsedTime(lastCheck) < TimeSpan.FromSeconds(5))
            return status;

        try
        {
            if (state is SessionState.Locked or SessionState.SignIn)
                status = await controller.EnterPinModeAsync(token)
                    ? "Controller pronto per il PIN."
                    : "In attesa di un DualShock 4 o DualSense.";
            else
            {
                await controller.RestoreNativeAsync(token);
                status = state == SessionState.Unlocked
                    ? "Controller in modalità nativa."
                    : "In attesa della console Windows.";
            }
            previous = state;
        }
        catch (OperationCanceledException) when (token.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception error)
        {
            status = error.Message;
            previous = state;
        }
        lastCheck = clock.GetTimestamp();
        return status;
    }
}
