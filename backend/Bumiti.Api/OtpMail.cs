using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

internal sealed class OtpMail(string key, string? from, string? script)
{
    public static OtpMail? Configure(IConfiguration config)
    {
        var url = config["Mail:GoogleUrl"]?.Trim();
        var gmailKey = config["Mail:GoogleKey"]?.Trim();
        // An incomplete Gmail configuration must never route an OTP through another provider.
        if (!string.IsNullOrEmpty(url) || !string.IsNullOrEmpty(gmailKey))
        {
            if (gmailKey is not { Length: >= 32 } || url is null ||
                !Regex.IsMatch(url, @"\Ahttps://script\.google\.com/macros/s/[A-Za-z0-9_-]+/exec\z")) return null;
            return new(gmailKey, null, url);
        }
        var resendKey = config["Mail:ApiKey"]?.Trim();
        var sender = config["Mail:From"]?.Trim();
        return string.IsNullOrEmpty(resendKey) || string.IsNullOrEmpty(sender) ? null : new(resendKey, sender, null);
    }

    public async Task<bool> Send(HttpClient client, string email, string purpose, string code, CancellationToken ct)
    {
        try
        {
            if (script != null)
            {
                var payload = JsonSerializer.Serialize(new
                {
                    email, purpose, code, issued = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
                });
                var signature = Convert.ToBase64String(HMACSHA256.HashData(
                    Encoding.UTF8.GetBytes(key), Encoding.UTF8.GetBytes(payload)));
                using var result = await client.PostAsJsonAsync(script, new { payload, signature }, ct);
                // Apps Script ContentService redirects to a one-time URL. Never repost the code.
                if (result.StatusCode is HttpStatusCode.Found or HttpStatusCode.SeeOther)
                {
                    var target = result.Headers.Location;
                    if (target is not { IsAbsoluteUri: true, Scheme: "https", Host: "script.googleusercontent.com",
                        IsDefaultPort: true, UserInfo: "" }) return false;
                    using var content = await client.GetAsync(target, ct);
                    return await Accepted(content, ct);
                }
                return await Accepted(result, ct);
            }

            var action = purpose switch { "reset" => "đặt lại mật khẩu", "bind" => "liên kết email", _ => "đăng ký" };
            using var request = new HttpRequestMessage(HttpMethod.Post, "https://api.resend.com/emails");
            request.Headers.Authorization = new("Bearer", key);
            request.Content = JsonContent.Create(new
            {
                from,
                to = new[] { email },
                subject = $"All in one · Mã {action}",
                text = $"Mã {action} của bạn là {code}. Mã có hiệu lực 10 phút. Hãy giữ kín mã và bỏ qua nếu bạn không yêu cầu."
            });
            using var response = await client.SendAsync(request, ct);
            return response.IsSuccessStatusCode;
        }
        catch (Exception ex) when (!ct.IsCancellationRequested &&
            ex is HttpRequestException or OperationCanceledException or JsonException or IOException or FormatException)
        {
            return false;
        }
    }

    private static async Task<bool> Accepted(HttpResponseMessage response, CancellationToken ct)
    {
        if (response.StatusCode != HttpStatusCode.OK) return false;
        using var doc = JsonDocument.Parse(await response.Content.ReadAsByteArrayAsync(ct));
        return doc.RootElement.ValueKind == JsonValueKind.Object &&
            doc.RootElement.TryGetProperty("ok", out var ok) && ok.ValueKind == JsonValueKind.True;
    }
}
