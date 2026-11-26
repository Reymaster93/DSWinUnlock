using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace DSWinUnlock.Manager;

internal sealed class HidHide
{
    private readonly string cli;

    public HidHide()
    {
        var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            "Nefarius Software Solutions", "HidHide");
        var x64 = Path.Combine(root, "x64", "HidHideCLI.exe");
        cli = File.Exists(x64) ? x64 : Path.Combine(root, "HidHideCLI.exe");
    }

    public bool Available => File.Exists(cli);

    public async Task<HashSet<string>> ReadSupportedPadsAsync(Regex selector, CancellationToken token)
    {
        using var result = JsonDocument.Parse(await RunAsync(token, "--dev-gaming"));
        var devices = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var container in result.RootElement.EnumerateArray())
        foreach (var device in container.GetProperty("devices").EnumerateArray())
        {
            var id = device.GetProperty("deviceInstancePath").GetString();
            if (device.GetProperty("present").GetBoolean() && id is not null && selector.IsMatch(id))
                devices.Add(id);
        }
        return devices;
    }

    public async Task<HidRules> ReadRulesAsync(CancellationToken token)
    {
        var output = await RunAsync(token, "--cloak-state", "--inv-state", "--dev-list", "--app-list");
        bool? cloak = null;
        bool? inverse = null;
        var devices = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var apps = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var line in output.Split('\n', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries))
        {
            if (line is "--cloak-on" or "--cloak-off")
                cloak = line == "--cloak-on";
            else if (line is "--inv-on" or "--inv-off")
                inverse = line == "--inv-on";
            else if (line.StartsWith("--dev-hide \"", StringComparison.Ordinal) && line.EndsWith('"'))
                devices.Add(line[12..^1]);
            else if (line.StartsWith("--app-reg \"", StringComparison.Ordinal) && line.EndsWith('"'))
                apps.Add(line[11..^1]);
            else
                throw new InvalidOperationException("Risposta inattesa da HidHide.");
        }
        return cloak.HasValue && inverse.HasValue ? new(cloak.Value, inverse.Value, devices, apps)
            : throw new InvalidOperationException("Stato HidHide incompleto.");
    }

    public async Task<string> RunAsync(CancellationToken token, params string[] arguments)
    {
        token.ThrowIfCancellationRequested();
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(token);
        deadline.CancelAfter(TimeSpan.FromSeconds(4));
        var start = new ProcessStartInfo(cli)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var argument in arguments)
            start.ArgumentList.Add(argument);
        using var process = Process.Start(start) ?? throw new InvalidOperationException("Avvio HidHide fallito.");
        try
        {
            var output = process.StandardOutput.ReadToEndAsync(deadline.Token);
            var error = process.StandardError.ReadToEndAsync(deadline.Token);
            await Task.WhenAll(output, error, process.WaitForExitAsync(deadline.Token));
            var errorMessage = (await error).Trim();
            if (process.ExitCode != 0 || errorMessage.Length > 0)
                throw new InvalidOperationException($"HidHide ({process.ExitCode}): {errorMessage}");
            return (await output).Trim();
        }
        catch (OperationCanceledException)
        {
            try { if (!process.HasExited) process.Kill(); }
            catch (InvalidOperationException) when (process.HasExited) { }
            token.ThrowIfCancellationRequested();
            throw new TimeoutException("HidHide non ha risposto entro il tempo previsto.");
        }
    }
}

internal sealed record HidRules(bool Cloak, bool Inverse, HashSet<string> Devices, HashSet<string> Apps);
