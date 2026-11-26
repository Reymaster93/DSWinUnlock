namespace PadSwitch.Core;

public enum SessionState { Unknown, Locked, Unlocked }
public enum ControllerMode { Xbox, PlayStation }
public enum ManagerEventKind { SessionChanged, CloakChanged, TaskStarted, TaskStopped, ModeApplied, Error, Recovered }

public sealed record ManagerEvent(ManagerEventKind Kind, string Detail);

public interface ISessionReader
{
    SessionState Read();
}

public interface IControllerSystem
{
    Task<bool> ReadCloakAsync(CancellationToken token);
    Task<bool> IsTaskRunningAsync(CancellationToken token);
    Task SetCloakAsync(bool enabled, CancellationToken token);
    Task StartTaskAsync(CancellationToken token);
    Task StopTaskAsync(CancellationToken token);
    bool HasSessionZeroProcess();
}

public sealed class ControllerManager(
    ISessionReader session,
    IControllerSystem system,
    TimeProvider clock,
    Action<ManagerEvent> report)
{
    private SessionState? previousState;
    private ControllerMode? appliedMode;
    private long lastCheck;
    private string? lastError;

    // Call from a single worker. The delay starts after each completed iteration.
    public async Task RunAsync(CancellationToken token)
    {
        while (true)
        {
            token.ThrowIfCancellationRequested();
            await PollAsync(token);
            await Task.Delay(TimeSpan.FromSeconds(1), clock, token);
        }
    }

    public async Task PollAsync(CancellationToken token = default)
    {
        token.ThrowIfCancellationRequested();
        try
        {
            var state = session.Read();
            if (state != previousState)
            {
                Publish(ManagerEventKind.SessionChanged, state.ToString());
                previousState = state;
            }

            var desired = state == SessionState.Unlocked ? ControllerMode.PlayStation : ControllerMode.Xbox;
            if (desired != appliedMode || clock.GetElapsedTime(lastCheck) >= TimeSpan.FromSeconds(10))
            {
                await ApplyAsync(desired, token);
                if (desired != appliedMode)
                    Publish(ManagerEventKind.ModeApplied, desired.ToString());
                appliedMode = desired;
                lastCheck = clock.GetTimestamp();
            }

            if (lastError is not null)
            {
                Publish(ManagerEventKind.Recovered, lastError);
                lastError = null;
            }
        }
        catch (Exception error) when (error is not OperationCanceledException)
        {
            appliedMode = null;
            if (error.Message != lastError)
            {
                lastError = error.Message;
                Publish(ManagerEventKind.Error, error.Message);
            }
        }
    }

    private async Task ApplyAsync(ControllerMode desired, CancellationToken token)
    {
        var cloaked = await system.ReadCloakAsync(token);
        var running = await system.IsTaskRunningAsync(token);

        if (desired == ControllerMode.Xbox)
        {
            if (!cloaked)
            {
                await system.SetCloakAsync(true, token);
                Publish(ManagerEventKind.CloakChanged, "--cloak-on");
            }

            if (!running)
            {
                await system.StartTaskAsync(token);
                Publish(ManagerEventKind.TaskStarted, "DS4Windows");
            }

            return;
        }

        if (running)
        {
            await system.StopTaskAsync(token);
            Publish(ManagerEventKind.TaskStopped, "DS4Windows");
        }

        if (system.HasSessionZeroProcess())
            throw new InvalidOperationException("In attesa della chiusura di DS4Windows in Sessione 0.");

        if (cloaked)
        {
            await system.SetCloakAsync(false, token);
            Publish(ManagerEventKind.CloakChanged, "--cloak-off");
        }
    }

    private void Publish(ManagerEventKind kind, string detail) => report(new(kind, detail));
}
