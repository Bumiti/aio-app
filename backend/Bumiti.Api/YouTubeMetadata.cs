using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;

internal sealed record YouTubePreview(string Title, string Channel, string Thumbnail);

internal sealed partial class YouTubeMetadata(HttpClient client)
{
    public async Task<YouTubePreview?> Fetch(string id, CancellationToken ct)
    {
        var watch = Uri.EscapeDataString("https://www.youtube.com/watch?v=" + id);
        using var response = await client.GetAsync("oembed?format=json&url=" + watch, ct);
        if (response.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden)
            return null;
        response.EnsureSuccessStatusCode();
        using var json = await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync(ct), cancellationToken: ct);
        var title = ReadText(json.RootElement, "title", 300);
        if (title.Length == 0) return null;
        return new YouTubePreview(title, ReadText(json.RootElement, "author_name", 150),
            $"https://i.ytimg.com/vi/{id}/hqdefault.jpg");
    }

    private static string ReadText(JsonElement element, string key, int limit)
    {
        if (!element.TryGetProperty(key, out var value) || value.ValueKind != JsonValueKind.String) return "";
        var text = value.GetString()!.Trim();
        return text.Length > limit ? text[..limit] : text;
    }

    [GeneratedRegex("^[A-Za-z0-9_-]{11}$", RegexOptions.CultureInvariant)]
    private static partial Regex VideoId();

    public static bool ValidId(string id) => id.Length == 11 && VideoId().IsMatch(id);
}
