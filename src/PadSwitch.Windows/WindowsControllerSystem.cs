using System.Diagnostics;
using PadSwitch.Core;

namespace PadSwitch.Windows;

public sealed class WindowsControllerSystem(bool requireLegacyInactive = false) : IControllerSystem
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

    private const string CheckLegacy =
        "$legacy = @(Get-ScheduledTask | Where-Object TaskName -eq 'DS4Windows-Manager'); " +
        "if ($legacy | Where-Object { $_.Settings.Enabled -or $_.State -eq 'Running' }) " +
        "{ throw 'Il Manager PowerShell e ancora abilitato o in esecuzione.' }; ";

    public async Task<bool> ReadCloakAsync(CancellationToken token) =>
        (await RunAsync(hidHideCli, token, "--cloak-state")) switch
        {
            "--cloak-on" => true,
            "--cloak-off" => false,
            var result => throw new InvalidOperationException($"Stato HidHide inatteso: {result}")
        };

    public Task<string> ReadTaskStateAsync(CancellationToken token) =>
        RunTaskCommandAsync("$tasks[0].State.ToString()", token);

    public static async Task<(ManagerTaskState PadSwitch, ManagerTaskState Legacy)> ReadManagersAsync(
        CancellationToken token)
    {
        const string command =
            "$ErrorActionPreference = 'Stop'; $tasks = @(Get-ScheduledTask -TaskPath '\\'); " +
            "foreach ($name in 'PadSwitch-Manager','DS4Windows-Manager') { " +
            "$task = $tasks | Where-Object TaskName -eq $name; " +
            "if (!$task) { 'Missing' } elseif ($task.State -in 'Running','Queued') { 'Running' } " +
            "elseif ($task.Settings.Enabled) { 'Enabled' } else { 'Disabled' } }";
        var statuses = (await RunAsync(PowerShell, token, "-NoProfile", "-NonInteractive", "-Command", command))
            .Split('\n', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
        if (statuses.Length != 2 || !Enum.TryParse(statuses[0], out ManagerTaskState padSwitch) ||
            !Enum.TryParse(statuses[1], out ManagerTaskState legacy))
            throw new InvalidOperationException("Stato dei Manager non riconosciuto.");
        return (padSwitch, legacy);
    }

    public async Task<bool> IsTaskRunningAsync(CancellationToken token) =>
        (await ReadTaskStateAsync(token)) switch
        {
            "Running" or "Queued" => true,
            "Ready" => false,
            "Disabled" => throw new InvalidOperationException("L'attività DS4Windows-Startup è disabilitata."),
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

    private Task<string> RunTaskCommandAsync(string command, CancellationToken token) =>
        RunAsync(PowerShell, token, "-NoProfile", "-NonInteractive", "-Command",
            GetTask + (requireLegacyInactive ? CheckLegacy : "") + command);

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

public enum ManagerTaskState { Missing, Disabled, Enabled, Running }
