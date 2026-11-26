using System.Runtime.InteropServices;
using DSWinUnlock.Core;

namespace DSWinUnlock.Windows;

public sealed class ConsoleSessionReader : ISessionReader
{
    private const int WtsSessionInfoEx = 25;
    private const int WtsActive = 0;
    private const int WtsUserName = 5;

    public SessionState Read()
    {
        var id = WTSGetActiveConsoleSessionId();
        if (id == uint.MaxValue)
            return SessionState.Unknown;

        try
        {
            if (!WTSQuerySessionInformationW(nint.Zero, id, WtsSessionInfoEx, out var buffer, out var size))
                return SessionState.Unknown;

            try
            {
                if (buffer == nint.Zero || size < 20 || Marshal.ReadInt32(buffer, 0) != 1 ||
                    unchecked((uint)Marshal.ReadInt32(buffer, 8)) != id)
                    return SessionState.Unknown;

                var connection = Marshal.ReadInt32(buffer, 12);
                var flags = Marshal.ReadInt32(buffer, 16);
                return flags switch
                {
                    0 => SessionState.Locked,
                    _ when connection == WtsActive => ReadUserState(id, flags),
                    _ => SessionState.Unknown
                };
            }
            finally
            {
                if (buffer != nint.Zero)
                    WTSFreeMemory(buffer);
            }
        }
        catch (ExternalException)
        {
            return SessionState.Unknown;
        }
    }

    private static SessionState ReadUserState(uint id, int flags)
    {
        if (!WTSQuerySessionInformationW(nint.Zero, id, WtsUserName, out var buffer, out var size))
            return SessionState.Unknown;
        try
        {
            if (buffer == nint.Zero || size < sizeof(char))
                return SessionState.Unknown;
            if (Marshal.ReadInt16(buffer) == 0)
                return SessionState.SignIn;
            return flags == 1 ? SessionState.Unlocked : SessionState.Unknown;
        }
        finally
        {
            if (buffer != nint.Zero)
                WTSFreeMemory(buffer);
        }
    }

    [DllImport("kernel32.dll", ExactSpelling = true)]
    private static extern uint WTSGetActiveConsoleSessionId();

    [DllImport("wtsapi32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool WTSQuerySessionInformationW(
        nint server, uint sessionId, int infoClass, out nint buffer, out uint bytesReturned);

    [DllImport("wtsapi32.dll", ExactSpelling = true)]
    private static extern void WTSFreeMemory(nint buffer);
}
