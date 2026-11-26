namespace DSWinUnlock.Manager;

internal sealed class ManagerLog(string path)
{
    public void Write(string message)
    {
        var line = $"{DateTimeOffset.Now:yyyy-MM-dd HH:mm:ss zzz} {message}";
        try
        {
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
