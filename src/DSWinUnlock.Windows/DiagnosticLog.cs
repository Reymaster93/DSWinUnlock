namespace DSWinUnlock.Windows;

public sealed class DiagnosticLog(string path, bool createDirectory = false)
{
    public const string ServiceFileName = "service.log";
    public static string ServiceDirectory => Path.Combine(WindowsServiceControl.InstallPath, "Service");
    public static string ControlPath => Path.Combine(ServiceDirectory, "control.log");
    public static string ApplicationPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), WindowsServiceControl.Name, "app.log");

    public void Write(string message)
    {
        var line = $"{DateTimeOffset.Now:yyyy-MM-dd HH:mm:ss zzz} {message}";
        try
        {
            if (createDirectory && Path.GetDirectoryName(path) is { Length: > 0 } directory)
                Directory.CreateDirectory(directory);

            if (File.Exists(path) && new FileInfo(path).Length > 1024 * 1024)
                File.Move(path, path + ".old", overwrite: true);

            File.AppendAllText(path, line + Environment.NewLine);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Console.Error.WriteLine($"Log non disponibile: {error.Message}");
            Console.Error.WriteLine(line);
        }
    }
}
