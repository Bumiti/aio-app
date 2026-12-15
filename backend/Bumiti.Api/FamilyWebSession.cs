using System.Globalization;
using System.Security.Cryptography;
using System.Text;

internal sealed class FamilyWebSession(byte[] familyKey)
{
    private const string CookieName = "__Host-bumiti-session";
    private const string WebHeader = "X-Bumiti-Web";
    private static readonly TimeSpan Lifetime = TimeSpan.FromDays(30);
    private readonly byte[] signingKey = HMACSHA256.HashData(familyKey, "Bumiti web session v1"u8);

    public static bool MatchesBearer(HttpRequest request, byte[]? expected)
    {
        var header = request.Headers.Authorization.ToString();
        return expected is not null && header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase)
            && CryptographicOperations.FixedTimeEquals(expected, SHA256.HashData(Encoding.UTF8.GetBytes(header[7..])));
    }

    public bool IsAuthenticated(HttpRequest request)
    {
        if (!IsWebRequest(request) || !request.Cookies.TryGetValue(CookieName, out var token))
            return false;

        var separator = token.IndexOf('.');
        if (separator < 1 || token.Length - separator != 65)
            return false;
        var expiry = token[..separator];
        if (!long.TryParse(expiry, NumberStyles.None, CultureInfo.InvariantCulture, out var expiration)
            || expiration <= DateTimeOffset.UtcNow.ToUnixTimeSeconds())
            return false;
        return CryptographicOperations.FixedTimeEquals(
            Encoding.ASCII.GetBytes(Sign(expiry)),
            Encoding.ASCII.GetBytes(token[(separator + 1)..]));
    }

    public void Map(WebApplication app)
    {
        var session = app.MapGroup("/api/web/session");
        session.AddEndpointFilter(async (ctx, next) =>
        {
            ctx.HttpContext.Response.Headers.CacheControl = "no-store";
            return IsWebRequest(ctx.HttpContext.Request)
                ? await next(ctx)
                : Results.BadRequest();
        });
        session.MapGet("", (HttpRequest request) =>
            IsAuthenticated(request) ? Results.NoContent() : Results.Unauthorized());
        session.MapPost("", (HttpContext context) =>
        {
            if (!MatchesBearer(context.Request, familyKey)) return Results.Unauthorized();
            var expiry = DateTimeOffset.UtcNow.Add(Lifetime).ToUnixTimeSeconds()
                .ToString(CultureInfo.InvariantCulture);
            var options = Cookie();
            options.MaxAge = Lifetime;
            context.Response.Cookies.Append(CookieName, $"{expiry}.{Sign(expiry)}", options);
            return Results.NoContent();
        });
        session.MapDelete("", (HttpResponse response) =>
        {
            response.Cookies.Delete(CookieName, Cookie());
            return Results.NoContent();
        });
    }

    // Same-origin browser calls can send this header. Cross-origin scripts require
    // a preflight, and this app does not enable CORS.
    private static bool IsWebRequest(HttpRequest request) => request.Headers[WebHeader] == "1";

    private string Sign(string expiry) =>
        Convert.ToHexString(HMACSHA256.HashData(signingKey, Encoding.ASCII.GetBytes(expiry)));

    private static CookieOptions Cookie() => new()
    {
        Path = "/",
        HttpOnly = true,
        Secure = true,
        SameSite = SameSiteMode.Strict,
    };
}
