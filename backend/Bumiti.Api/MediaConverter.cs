using System.Text.Json;

internal sealed class MediaConverter(IConfiguration configuration, IHttpClientFactory clients, ILogger<MediaConverter> logger)
{
    private readonly SemaphoreSlim slots = new(2);
    public async Task<IResult?> Download(string id, string format, CancellationToken ct)
    {
        var key = configuration["Music:ConverterKey"];
        if (string.IsNullOrWhiteSpace(key)) return null;
        if (!await slots.WaitAsync(0, ct)) return Results.StatusCode(429);
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(TimeSpan.FromSeconds(70));
        var token = timeout.Token;
        try
        {
            using var client = clients.CreateClient("converter");
            client.MaxResponseContentBufferSize = 65536;
            using var request = new HttpRequestMessage(HttpMethod.Post, "https://cnv.cx/v2/converter");
            request.Headers.Add("key", key);
            request.Headers.Add("Origin", "https://frame.y2meta-uk.com");
            request.Headers.Referrer = new Uri("https://frame.y2meta-uk.com/");
            request.Content = new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["link"] = "https://youtu.be/" + id,
                ["format"] = format,
                ["audioBitrate"] = "320",
                ["videoQuality"] = "720",
                ["filenameStyle"] = "pretty",
                ["vCodec"] = "h264"
            });
            using var response = await client.SendAsync(request, token);
            response.EnsureSuccessStatusCode();
            using var doc = JsonDocument.Parse(await response.Content.ReadAsByteArrayAsync(token));
            if (doc.RootElement.ValueKind != JsonValueKind.Object ||
                !doc.RootElement.TryGetProperty("url", out var url) || url.ValueKind != JsonValueKind.String ||
                !Uri.TryCreate(url.GetString(), UriKind.Absolute, out var source) || source.Scheme != "https" ||
                !source.IsDefaultPort || source.UserInfo.Length > 0 || !source.Host.EndsWith(".yt-dl.click", StringComparison.Ordinal))
                return null;
            // Download the short-lived URL from the same server. Never forward the converter key.
            using var file = await client.GetAsync(source, HttpCompletionOption.ResponseHeadersRead, token);
            file.EnsureSuccessStatusCode();
            long limit = (format == "mp4" ? 150L : 50L) * 1024 * 1024;
            if (file.Content.Headers.ContentLength > limit) return Results.Json(new { reason = "limit" }, statusCode: 422);
            await using var data = await file.Content.ReadAsStreamAsync(token);
            var stream = new FileStream(Path.Combine(Path.GetTempPath(), Path.GetRandomFileName()), FileMode.CreateNew, FileAccess.ReadWrite,
                FileShare.None, 81920, FileOptions.Asynchronous | FileOptions.DeleteOnClose);
            try
            {
                var buffer = new byte[81920];
                int count;
                while ((count = await data.ReadAsync(buffer, token)) > 0)
                {
                    if (stream.Length + count > limit) return Results.Json(new { reason = "limit" }, statusCode: 422);
                    await stream.WriteAsync(buffer.AsMemory(0, count), token);
                }
                if (stream.Length < 12 || file.Content.Headers.ContentLength is long expected && stream.Length != expected) return null;
                stream.Position = 0;
                await stream.ReadExactlyAsync(buffer.AsMemory(0, 12), token);
                if (format == "mp4" ? !buffer.AsSpan(4, 4).SequenceEqual("ftyp"u8) :
                    !buffer.AsSpan(0, 3).SequenceEqual("ID3"u8) && !(buffer[0] == 255 && (buffer[1] & 0xe6) == 0xe2)) return null;
                stream.Position = 0;
                var result = Results.File(stream, format == "mp4" ? "video/mp4" : "audio/mpeg", id + "." + format);
                stream = null;
                logger.LogInformation("Converter returned a validated {Format} file", format);
                return result;
            }
            finally { if (stream != null) await stream.DisposeAsync(); }
        }
        catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or IOException or JsonException or OperationCanceledException)
        {
            logger.LogWarning("Converter failed ({Code}); using local tool", (e as HttpRequestException)?.StatusCode);
            return null;
        }
        finally { slots.Release(); }
    }
}
