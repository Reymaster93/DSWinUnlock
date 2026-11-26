using System.ComponentModel;
using System.Runtime.InteropServices;
using System.ServiceProcess;
using Microsoft.Win32.SafeHandles;

namespace DSWinUnlock.Windows;

public enum ServiceRunState { Missing, Stopped, Starting, Running, Stopping, Other }

public readonly record struct ServiceSnapshot(ServiceRunState State, bool Automatic, bool Disabled)
{
    public bool CanEnable => State == ServiceRunState.Stopped ||
        (State == ServiceRunState.Running && !Automatic);

    public bool CanDisable => State == ServiceRunState.Running ||
        (State == ServiceRunState.Stopped && !Disabled);
}

public static class WindowsServiceControl
{
    public const string Name = "DSWinUnlock";
    public static string InstallPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), Name);

    private const int ErrorServiceDoesNotExist = 1060;
    private const uint NoChange = uint.MaxValue;
    private static readonly TimeSpan TransitionTimeout = TimeSpan.FromSeconds(40);

    public static ServiceSnapshot Read()
    {
        using var controller = new ServiceController(Name);
        try
        {
            var state = controller.Status switch
            {
                ServiceControllerStatus.Stopped => ServiceRunState.Stopped,
                ServiceControllerStatus.StartPending => ServiceRunState.Starting,
                ServiceControllerStatus.Running => ServiceRunState.Running,
                ServiceControllerStatus.StopPending => ServiceRunState.Stopping,
                _ => ServiceRunState.Other
            };
            var start = controller.StartType;
            return new(state, start == ServiceStartMode.Automatic, start == ServiceStartMode.Disabled);
        }
        catch (InvalidOperationException error) when (
            error.InnerException is Win32Exception { NativeErrorCode: ErrorServiceDoesNotExist })
        {
            return new(ServiceRunState.Missing, false, false);
        }
    }

    public static void SetEnabled(bool enabled)
    {
        using var gate = new Mutex(false, @"Global\DSWinUnlock.ServiceControl");
        try
        {
            if (!gate.WaitOne(0))
                throw new InvalidOperationException("È già in corso un cambio di stato.");
        }
        catch (AbandonedMutexException)
        {
            // Restart from the actual SCM state.
        }

        try
        {
            using var controller = new ServiceController(Name);
            var target = enabled ? ServiceControllerStatus.Running : ServiceControllerStatus.Stopped;
            switch (controller.Status)
            {
                case ServiceControllerStatus.StartPending:
                    controller.WaitForStatus(ServiceControllerStatus.Running, TransitionTimeout);
                    break;
                case ServiceControllerStatus.StopPending:
                    controller.WaitForStatus(ServiceControllerStatus.Stopped, TransitionTimeout);
                    break;
            }

            controller.Refresh();
            var previousStartMode = controller.StartType;
            var desiredStartMode = enabled ? ServiceStartMode.Automatic : ServiceStartMode.Disabled;
            if (previousStartMode != desiredStartMode)
                SetStartMode(desiredStartMode);
            try
            {
                if (controller.Status != target)
                {
                    if (enabled)
                        controller.Start();
                    else
                        controller.Stop(false);
                    controller.WaitForStatus(target, TransitionTimeout);
                }
            }
            catch (Exception operationError)
            {
                if (previousStartMode != desiredStartMode)
                {
                    try { SetStartMode(previousStartMode); }
                    catch (Exception rollbackError)
                    {
                        throw new AggregateException(
                            "Il cambio di stato e il ripristino dell’avvio automatico sono falliti.",
                            operationError, rollbackError);
                    }
                }
                throw;
            }
        }
        finally
        {
            gate.ReleaseMutex();
        }
    }

    private static void SetStartMode(ServiceStartMode mode)
    {
        const uint scManagerConnect = 0x0001;
        const uint serviceChangeConfig = 0x0002;
        using var manager = OpenSCManagerW(null, null, scManagerConnect);
        if (manager.IsInvalid)
            throw new Win32Exception(Marshal.GetLastWin32Error());
        using var service = OpenServiceW(manager, Name, serviceChangeConfig);
        if (service.IsInvalid ||
            !ChangeServiceConfigW(service, NoChange, (uint)mode, NoChange,
                null, null, IntPtr.Zero, null, null, null, null))
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
    private static extern ServiceHandle OpenSCManagerW(string? machine, string? database, uint access);

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
    private static extern ServiceHandle OpenServiceW(ServiceHandle manager, string service, uint access);

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool ChangeServiceConfigW(ServiceHandle service, uint serviceType, uint startType,
        uint errorControl, string? binaryPath, string? group, IntPtr tag, string? dependencies,
        string? account, string? password, string? displayName);

    private sealed class ServiceHandle : SafeHandleZeroOrMinusOneIsInvalid
    {
        private ServiceHandle() : base(true) { }

        protected override bool ReleaseHandle() => CloseServiceHandle(handle);

        [DllImport("advapi32.dll", ExactSpelling = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CloseServiceHandle(IntPtr handle);
    }
}
