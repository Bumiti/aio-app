using System.ComponentModel;
using System.Diagnostics;

internal sealed class YouTubeAudio(IConfiguration configuration)
{
    private const int MaxBytes = 50 * 1024 * 1024;
    private readonly SemaphoreSlim _capacity = new(1);

    public async Task<IResult> Download(string id, HttpContext context, CancellationToken ct)
    {
        var executable = configuration["Music:Downloader"];
        if (string.IsNullOrWhiteSpace(executable)) return Results.StatusCode(503);
        if (!await _capacity.WaitAsync(0, ct)) return Results.StatusCode(429);
        DirectoryInfo? workspace = null;
        try
        {
            workspace = Directory.CreateTempSubdirectory("aio-mp3-");
            var stem = Path.Combine(workspace.FullName, "track");
            using var process = new Process
            {
                StartInfo = new ProcessStartInfo(executable)
                {
                    WorkingDirectory = workspace.FullName,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true
                }
            };
            var environment = process.StartInfo.Environment;
            foreach (var key in environment.Keys.ToList())
                if (key is not ("PATH" or "Path" or "SYSTEMROOT" or "SystemRoot" or "WINDIR" or "TEMP" or "TMP" or "LANG"))
                    environment.Remove(key);

            string[] arguments = [
                "--ignore-config", "--no-cache-dir", "--no-playlist", "--quiet",
                "--no-js-runtimes", "--js-runtimes", "node",
                "--socket-timeout", "12", "--retries", "1", "--fragment-retries", "1",
                "--match-filter", "!is_live & duration <= 1200",
                "--max-filesize", "40M", "--format", "bestaudio",
                "--extract-audio", "--audio-format", "mp3", "--audio-quality", "128K",
                "--output", stem + ".%(ext)s"
            ];
            foreach (var argument in arguments) process.StartInfo.ArgumentList.Add(argument);
            var ffmpeg = configuration["Music:FfmpegDirectory"];
            if (!string.IsNullOrWhiteSpace(ffmpeg))
            {
                process.StartInfo.ArgumentList.Add("--ffmpeg-location");
                process.StartInfo.ArgumentList.Add(ffmpeg);
            }
            process.StartInfo.ArgumentList.Add("--");
            process.StartInfo.ArgumentList.Add("https://www.youtube.com/watch?v=" + id);
            if (!process.Start()) return Results.StatusCode(503);
            var drain = Task.WhenAll(
                process.StandardOutput.BaseStream.CopyToAsync(Stream.Null, ct),
                process.StandardError.BaseStream.CopyToAsync(Stream.Null, ct));
            using var deadline = CancellationTokenSource.CreateLinkedTokenSource(ct);
            deadline.CancelAfter(TimeSpan.FromSeconds(80));
            try
            {
                await process.WaitForExitAsync(deadline.Token);
            }
            catch (OperationCanceledException)
            {
                if (!process.HasExited) process.Kill(entireProcessTree: true);
                await process.WaitForExitAsync(CancellationToken.None);
                if (ct.IsCancellationRequested) throw;
                return Results.StatusCode(504);
            }
            await drain;

            var output = new FileInfo(stem + ".mp3");
            if (process.ExitCode != 0 || !output.Exists || output.Length is <= 0 or > MaxBytes)
                return Results.UnprocessableEntity();
            var folder = workspace.FullName;
            var stream = output.OpenRead();
            context.Response.OnCompleted(() =>
            {
                RemoveWorkspace(folder);
                return Task.CompletedTask;
            });
            workspace = null;
            return Results.File(stream, "audio/mpeg", fileDownloadName: id + ".mp3");
        }
        catch (Win32Exception)
        {
            return Results.StatusCode(503);
        }
        finally
        {
            if (workspace is not null) RemoveWorkspace(workspace.FullName);
            _capacity.Release();
        }
    }

    private static void RemoveWorkspace(string folder)
    {
        try { Directory.Delete(folder, recursive: true); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
}
