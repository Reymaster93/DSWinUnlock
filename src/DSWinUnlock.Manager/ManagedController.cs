using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.RegularExpressions;
using DSWinUnlock.Core;
using DSWinUnlock.Windows;

namespace DSWinUnlock.Manager;

internal sealed class ManagedController(string stateDirectory) : IManagedController
{
    private static readonly StringComparer Paths = StringComparer.OrdinalIgnoreCase;
    private static readonly Regex SonyPad = new(
        @"^HID\\[^\\]*(?:VID_054C&PID_|VID&[0-9A-F]{4}054C_PID&)(05C4|09CC|0CE6)(?![0-9A-F])",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    private readonly string engine = Path.Combine(WindowsServiceControl.InstallPath, "Engine", "DS4Windows.exe");
    private readonly string journal = Path.Combine(stateDirectory, "visibility.json");
    private readonly HidHide hidHide = new();
    private VisibilityLease? activeLease;
    private int xboxSlots;

    public async Task<bool> EnterPinModeAsync(CancellationToken token)
    {
        CheckEngine();
        var pads = await hidHide.ReadSupportedPadsAsync(SonyPad, token);
        if (pads.Count != 1 || HasForeignEngine())
        {
            await RestoreNativeAsync(token);
            if (pads.Count > 1)
                throw new InvalidOperationException("Sono collegati più controller compatibili. Scollegane uno per il PIN.");
            if (pads.Count == 1)
                throw new InvalidOperationException("Un’altra istanza di DS4Windows è in esecuzione. I suoi profili sono stati conservati.");
            return false;
        }

        var device = pads.Single();
        if (activeLease is { } existing &&
            Paths.Equals(existing.Device, device) && (ReadXboxSlots() & xboxSlots) != 0 &&
            HasOwnedEngine())
        {
            var current = await hidHide.ReadRulesAsync(token);
            if (current.Cloak && !current.Inverse && current.Devices.Contains(device) && current.Apps.Contains(engine))
                return true;
        }

        await RestoreNativeAsync(token);
        var rules = await hidHide.ReadRulesAsync(token);
        var lease = VisibilityLease.Acquire(device, rules.Cloak, rules.Inverse, rules.Devices, rules.Apps.Contains(engine));
        try
        {
            if (lease.RegisterEngine)
            {
                // This DS4Windows release registers itself at startup. Record our
                // authorization before launch and leave device rules untouched here.
                WriteLease(lease with { EnableCloak = false, HideDevice = false });
                await hidHide.RunAsync(token, "--app-reg", engine);
            }

            var before = ReadXboxSlots();
            using var process = Process.Start(new ProcessStartInfo(engine)
            {
                WorkingDirectory = Path.GetDirectoryName(engine)!,
                UseShellExecute = false,
                CreateNoWindow = true,
                ArgumentList = { "-m" }
            }) ?? throw new InvalidOperationException("Impossibile avviare DS4Windows dedicato.");

            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(token);
            timeout.CancelAfter(TimeSpan.FromSeconds(8));
            try
            {
                while (!process.HasExited && (xboxSlots = ReadXboxSlots() & ~before) == 0)
                    await Task.Delay(250, timeout.Token);
            }
            catch (OperationCanceledException) when (!token.IsCancellationRequested)
            {
                throw new InvalidOperationException("DS4Windows non ha creato un controller Xbox rilevabile.");
            }
            if (process.HasExited)
                throw new InvalidOperationException("DS4Windows si è chiuso prima di attivare il controller Xbox.");

            // Recheck global rules after starting the emulator, before touching the filter.
            rules = await hidHide.ReadRulesAsync(token);
            if (!rules.Apps.Contains(engine) || VisibilityLease.Acquire(device, rules.Cloak, rules.Inverse,
                rules.Devices, engineRegistered: true) != (lease with { RegisterEngine = false }))
                throw new InvalidOperationException("Le regole HidHide sono cambiate durante l’avvio.");

            WriteLease(lease);
            var commands = new List<string> { "--dev-hide", device };

            if (lease.EnableCloak)
                commands.Add("--cloak-on");
            await hidHide.RunAsync(token, [.. commands]);
            var verified = await hidHide.ReadRulesAsync(token);
            if (!verified.Cloak || verified.Inverse || !verified.Devices.Contains(device) || !verified.Apps.Contains(engine))
                throw new InvalidOperationException("Impossibile verificare il filtro HidHide.");

            activeLease = lease;
            return true;
        }
        catch
        {
            using var cleanup = new CancellationTokenSource(TimeSpan.FromSeconds(16));
            await RestoreNativeAsync(cleanup.Token);
            throw;
        }
    }

    public async Task RestoreNativeAsync(CancellationToken token)
    {
        foreach (var process in Process.GetProcessesByName("DS4Windows"))
        {
            using (process)
            {
                if (!IsOwned(process))
                    continue;
                try
                {
                    if (!process.HasExited)
                        process.Kill();
                }
                catch (InvalidOperationException) when (process.HasExited) { }
                await process.WaitForExitAsync(token);
            }
        }

        activeLease = null;
        xboxSlots = 0;

        string journalContents;
        try { journalContents = await File.ReadAllTextAsync(journal, token); }
        catch (FileNotFoundException) { return; }
        catch (DirectoryNotFoundException) { return; }

        var lease = JsonSerializer.Deserialize<VisibilityLease>(journalContents);
        if (lease is null || !SonyPad.IsMatch(lease.Device))
            throw new InvalidOperationException("Registro di ripristino di DSWinUnlock non valido.");

        var before = await hidHide.ReadRulesAsync(token);
        var restoreGlobal = before.Cloak && !before.Inverse && lease.CanRestoreGlobalCloak(before.Devices);
        var commands = new List<string>();
        if (lease.HideDevice && before.Devices.Contains(lease.Device))
            commands.AddRange(["--dev-unhide", lease.Device]);
        if (lease.RegisterEngine && before.Apps.Contains(engine))
            commands.AddRange(["--app-unreg", engine]);
        if (restoreGlobal)
            commands.Add("--cloak-off");
        if (commands.Count > 0)
            await hidHide.RunAsync(token, [.. commands]);

        var after = await hidHide.ReadRulesAsync(token);
        if ((lease.HideDevice && after.Devices.Contains(lease.Device)) || (lease.RegisterEngine && after.Apps.Contains(engine)) ||
            (restoreGlobal && after.Cloak))
            throw new InvalidOperationException("Ripristino HidHide incompleto. Il servizio riproverà.");

        File.Delete(journal);
    }

    public void RestoreNative()
    {
        using var deadline = new CancellationTokenSource(TimeSpan.FromSeconds(16));
        RestoreNativeAsync(deadline.Token).GetAwaiter().GetResult();
    }

    public void CheckEngine()
    {
        var portableData = Path.GetDirectoryName(engine)!;
        if (!File.Exists(engine) || !File.Exists(Path.Combine(portableData, "Profiles.xml")) ||
            !File.Exists(Path.Combine(portableData, "Auto Profiles.xml")) ||
            !File.Exists(Path.Combine(portableData, "Profiles", "DSWinUnlock-PIN.xml")) || !hidHide.Available)
            throw new InvalidOperationException("Integrazione DS4Windows e HidHide da preparare per DSWinUnlock.");
        var accountData = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "DS4Windows");
        if (File.Exists(Path.Combine(accountData, "Auto Profiles.xml")) || File.Exists(Path.Combine(accountData, "Profiles.xml")))
            throw new InvalidOperationException("Esiste già un profilo DS4Windows nell’account del servizio.");
    }

    private void WriteLease(VisibilityLease lease)
    {
        var temporary = journal + ".tmp";
        File.WriteAllText(temporary, JsonSerializer.Serialize(lease));
        File.Move(temporary, journal, overwrite: true);
    }

    private bool HasForeignEngine() => AnyEngine(process => !IsOwned(process));
    private bool HasOwnedEngine() => AnyEngine(IsOwned);

    private static bool AnyEngine(Func<Process, bool> matches)
    {
        var processes = Process.GetProcessesByName("DS4Windows");
        try { return processes.Any(matches); }
        finally
        {
            foreach (var process in processes)
                process.Dispose();
        }
    }

    private bool IsOwned(Process process)
    {
        try
        {
            return !process.HasExited && process.SessionId == 0 && Paths.Equals(process.MainModule?.FileName, engine);
        }
        catch (InvalidOperationException) { return false; }
        catch (System.ComponentModel.Win32Exception) { return false; }
    }

    private static int ReadXboxSlots()
    {
        var slots = 0;
        for (uint index = 0; index < 4; index++)
        {
            if (XInputGetState(index, out _) == 0)
                slots |= 1 << (int)index;
        }
        return slots;
    }

    [DllImport("xinput1_4.dll", ExactSpelling = true)]
    private static extern uint XInputGetState(uint index, out XboxState state);

    [StructLayout(LayoutKind.Sequential, Size = 16)]
    private struct XboxState;
}
