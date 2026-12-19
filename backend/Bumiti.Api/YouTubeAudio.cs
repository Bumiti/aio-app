using System.ComponentModel;
using System.Diagnostics;

internal sealed class YouTubeAudio(IConfiguration configuration, ILogger<YouTubeAudio> logger)
{
    private const int MaxBytes = 50 * 1024 * 1024;
    private readonly SemaphoreSlim _capacity = new(1);

    public async Task<IResult> Download(string id, HttpContext context, CancellationToken ct, string format)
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
                "--max-filesize", format == "mp4" ? "150M" : "40M", "--format",
                format == "mp4" ? "bv[height<=720][vcodec^=avc1]+ba[ext=m4a]/b[ext=mp4][height<=720]" : "bestaudio/best",
                "--output", stem + ".%(ext)s"
            ];
            foreach (var argument in arguments) process.StartInfo.ArgumentList.Add(argument);
            string[] conversion = format == "mp4" ? ["--merge-output-format", "mp4"] : ["--extract-audio", "--audio-format", "mp3", "--audio-quality", "320K"];
            foreach (var arg in conversion) process.StartInfo.ArgumentList.Add(arg);
            var ffmpeg = configuration["Music:FfmpegDirectory"];
            if (!string.IsNullOrWhiteSpace(ffmpeg))
            {
                process.StartInfo.ArgumentList.Add("--ffmpeg-location");
                process.StartInfo.ArgumentList.Add(ffmpeg);
            }
            process.StartInfo.ArgumentList.Add("--");
            process.StartInfo.ArgumentList.Add("https://www.youtube.com/watch?v=" + id);
            if (!process.Start()) return Results.StatusCode(503);
            var stdout = process.StandardOutput.BaseStream.CopyToAsync(Stream.Null, ct);
            var reason = Classify(process.StandardError, ct);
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
            await stdout;
            var failure = await reason;

            var output = new FileInfo(stem + "." + format);
            if (output.Exists && output.Length > (format == "mp4" ? 3 * MaxBytes : MaxBytes)) failure = "limit";
            if (process.ExitCode != 0 || !output.Exists || output.Length <= 0 || failure == "limit")
            {
                logger.LogWarning("Media request failed for {Format} ({Reason}, exit {ExitCode})", format, failure, process.ExitCode);
                return Results.Json(new { reason = failure }, statusCode: 422);
            }
            var folder = workspace.FullName;
            var stream = output.OpenRead();
            context.Response.OnCompleted(() =>
            {
                RemoveWorkspace(folder);
                return Task.CompletedTask;
            });
            workspace = null;
            return Results.File(stream, format == "mp4" ? "video/mp4" : "audio/mpeg", fileDownloadName: id + "." + format);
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

    // Never send provider URLs, disk paths or raw diagnostics to clients.
    private static async Task<string> Classify(StreamReader reader, CancellationToken ct)
    {
        var reason = "unavailable";
        while (await reader.ReadLineAsync(ct) is string line)
        {
            var message = line.ToLowerInvariant();
            if (reason == "restricted") continue;
            if (message.Contains("private video") || message.Contains("age-restricted") || message.Contains("members-only"))
            {
                reason = "restricted";
                continue;
            }
            if (message.Contains("sign in") || message.Contains("confirm you") && message.Contains("bot"))
                reason = "verification";
            else if (reason == "verification") continue;
            else if (message.Contains("http error 403") || message.Contains("403 forbidden")) reason = "denied";
            else if (message.Contains("http error 429")) reason = "throttled";
            else if (message.Contains("ffmpeg") || message.Contains("ffprobe")) reason = "converter";
            else if (message.Contains("timed out")) reason = "timeout";
            else if (message.Contains("filesize") || message.Contains("larger than")) reason = "limit";
        }
        return reason;

    }

    private static void RemoveWorkspace(string folder)
    {
        try { Directory.Delete(folder, recursive: true); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
}
