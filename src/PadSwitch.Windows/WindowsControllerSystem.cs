using System.Diagnostics;
using PadSwitch.Core;

namespace PadSwitch.Windows;

// Integration adapter. The desktop app does not construct it.
public sealed class WindowsControllerSystem : IControllerSystem
{
    private readonly string hidHideCli = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
        @"Nefarius Software Solutions\HidHide\x64\HidHideCLI.exe");

    private static readonly string PowerShell = Path.Combine(
        Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");

    // Use the ScheduledTasks API so the state is independent of the Windows display language.
    private const string GetTask =
        "$ErrorActionPreference = 'Stop'; " +
        "$tasks = @(Get-ScheduledTask -TaskName 'DS4Windows-Startup'); " +
        "if ($tasks.Count -ne 1) { throw 'Expected exactly one DS4Windows-Startup task' }; ";

    public async Task<bool> ReadCloakAsync(CancellationToken token) =>
        (await RunAsync(hidHideCli, token, "--cloak-state")) switch
        {
            "--cloak-on" => true,
            "--cloak-off" => false,
            var result => throw new InvalidOperationException($"Stato HidHide inatteso: {result}")
        };

    public async Task<bool> IsTaskRunningAsync(CancellationToken token) =>
        (await RunTaskCommandAsync("if ($tasks[0].State -eq 'Running') { 'running' } else { 'idle' }", token)) switch
        {
            "running" => true,
            "idle" => false,
            var result => throw new InvalidOperationException($"Stato attività inatteso: {result}")
        };

    public Task SetCloakAsync(bool enabled, CancellationToken token) =>
        RunAsync(hidHideCli, token, enabled ? "--cloak-on" : "--cloak-off");

    public Task StartTaskAsync(CancellationToken token) =>
        RunTaskCommandAsync("$tasks[0] | Start-ScheduledTask", token);

    public Task StopTaskAsync(CancellationToken token) =>
        RunTaskCommandAsync("$tasks[0] | Stop-ScheduledTask", token);

    public bool HasSessionZeroProcess()
    {
        var processes = Process.GetProcessesByName("DS4Windows");
        try
        {
            foreach (var process in processes)
            {
                try
                {
                    if (process.SessionId == 0)
                        return true;
                }
                catch (InvalidOperationException) when (process.HasExited)
                {
                    // The process terminated during enumeration.
                }
            }

            return false;
        }
        finally
        {
            foreach (var process in processes)
                process.Dispose();
        }
    }

    private static Task<string> RunTaskCommandAsync(string command, CancellationToken token) =>
        RunAsync(PowerShell, token, "-NoProfile", "-NonInteractive", "-Command", GetTask + command);

    private static async Task<string> RunAsync(string path, CancellationToken token, params string[] arguments)
    {
        token.ThrowIfCancellationRequested();
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(token);
        timeout.CancelAfter(TimeSpan.FromSeconds(15));
        var startInfo = new ProcessStartInfo(path)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var argument in arguments)
            startInfo.ArgumentList.Add(argument);

        using var process = Process.Start(startInfo)
            ?? throw new InvalidOperationException($"Avvio fallito: {Path.GetFileName(path)}");
        try
        {
            var stdout = process.StandardOutput.ReadToEndAsync(timeout.Token);
            var stderr = process.StandardError.ReadToEndAsync(timeout.Token);
            await Task.WhenAll(stdout, stderr, process.WaitForExitAsync(timeout.Token));

            if (process.ExitCode != 0)
                throw new InvalidOperationException(
                    $"{Path.GetFileName(path)} ({process.ExitCode}): {(await stderr).Trim()}\n{(await stdout).Trim()}");
            return (await stdout).Trim();
        }
        catch (OperationCanceledException)
        {
            try
            {
                process.Kill(entireProcessTree: true);
            }
            catch (InvalidOperationException) when (process.HasExited)
            {
            }

            token.ThrowIfCancellationRequested();
            throw new TimeoutException($"Tempo scaduto: {Path.GetFileName(path)}");
        }
    }
}
