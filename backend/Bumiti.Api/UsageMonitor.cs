using System.Net;
using Npgsql;

internal static class UsageMonitor
{
    // Only app entry points, never a page title, search term or object ID.
    static readonly HashSet<string> Features = [
        "home", "expenses", "calendar", "categories", "music", "files", "vault",
        "connections", "weather", "clock", "water", "notes", "tasks", "qr",
        "addExpense", "notices", "settings", "profile", "search"
    ];
    internal record Visit(bool Consent, string? Feature, string? Device, string? Region, string? Country);

    public static async Task Initialize(NpgsqlDataSource db)
    {
        await using var cmd = db.CreateCommand("""
            CREATE TABLE IF NOT EXISTS aio_usage (
                id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                at timestamptz NOT NULL DEFAULT now(),
                user_id uuid NOT NULL REFERENCES tily_users(id) ON DELETE CASCADE,
                feature varchar(24) NOT NULL, device varchar(96) NOT NULL,
                region varchar(64) NOT NULL, country varchar(2) NOT NULL,
                ip inet, source varchar(12) NOT NULL
            );
            CREATE INDEX IF NOT EXISTS aio_usage_by_user ON aio_usage (user_id, at DESC);
            CREATE INDEX IF NOT EXISTS aio_usage_by_time ON aio_usage (at DESC);
            DELETE FROM aio_usage WHERE at < now() - interval '30 days';
            """);
        await cmd.ExecuteNonQueryAsync();
    }

    static async Task<Account?> Actor(HttpContext context, AccountStore accounts, CancellationToken ct)
    {
        var account = await accounts.Authenticate(AccountEndpoints.Token(context.Request), ct);
        if (account is null) return null;
        context.Items[typeof(Account)] = account;
        return account;
    }

    static bool ValidText(string? value, int max) => value is not null && value.Length <= max &&
        !value.Any(c => char.IsControl(c) || char.GetUnicodeCategory(c) == System.Globalization.UnicodeCategory.Format);

    // Diagnostic hints only. Forwarding headers are never used for access decisions.
    static (IPAddress? ip, string source, string country) Network(HttpContext context)
    {
        var req = context.Request;
        if (Environment.GetEnvironmentVariable("RENDER") == "true")
        {
            var country = req.Headers["CF-IPCountry"].ToString();
            if (country.Length != 2 || !country.All(char.IsAsciiLetterUpper) || country == "XX") country = "";
            var edge = req.Headers["CF-Connecting-IP"].ToString();
            if (IPAddress.TryParse(edge, out var ip)) return (ip, "edge", country);
            var forwarded = req.Headers["X-Forwarded-For"].ToString().Split(',')[0].Trim();
            return (IPAddress.TryParse(forwarded, out var remote) ? remote : null, "forwarded", country);
        }
        return (context.Connection.RemoteIpAddress, "direct", "");
    }

    public static void Map(WebApplication app, AccountStore accounts, NpgsqlDataSource db)
    {
        app.MapPost("/api/account/usage", async (HttpContext http, Visit visit, CancellationToken ct) =>
        {
            var actor = await Actor(http, accounts, ct);
            if (actor is null) return Results.Unauthorized();
            if (actor.Role != "member" || http.Request.Headers["X-Aio-User"] != actor.Id.ToString())
                return Results.StatusCode(403);
            if (!visit.Consent || visit.Feature is null || !Features.Contains(visit.Feature) ||
                !ValidText(visit.Device, 96) || string.IsNullOrWhiteSpace(visit.Device) ||
                !ValidText(visit.Region, 64) || visit.Country is null ||
                !(visit.Country.Length == 0 || visit.Country.Length == 2 && visit.Country.All(char.IsAsciiLetterUpper)))
                return Results.BadRequest();

            var (ip, source, country) = Network(http);
            await using var cmd = db.CreateCommand("""
                INSERT INTO aio_usage(user_id,feature,device,region,country,ip,source)
                SELECT @id,@feature,@device,@region,@country,NULLIF(@ip,'')::inet,@source
                WHERE (SELECT count(*) FROM aio_usage WHERE user_id=@id AND at > now()-interval '1 minute') < 60
                """);
            cmd.Parameters.AddWithValue("id", actor.Id);
            cmd.Parameters.AddWithValue("feature", visit.Feature);
            cmd.Parameters.AddWithValue("device", visit.Device.Trim());
            cmd.Parameters.AddWithValue("region", visit.Region!.Trim());
            cmd.Parameters.AddWithValue("country", country == "" ? visit.Country : country);
            cmd.Parameters.AddWithValue("ip", ip?.ToString() ?? "");
            cmd.Parameters.AddWithValue("source", source);
            return await cmd.ExecuteNonQueryAsync(ct) == 1 ? Results.NoContent() : Results.StatusCode(429);
        });

        app.MapDelete("/api/account/usage", async (HttpContext http, CancellationToken ct) =>
        {
            var actor = await Actor(http, accounts, ct);
            if (actor is null) return Results.Unauthorized();
            if (http.Request.Headers["X-Aio-User"] != actor.Id.ToString()) return Results.StatusCode(403);
            await using var cmd = db.CreateCommand("DELETE FROM aio_usage WHERE user_id=@id");
            cmd.Parameters.AddWithValue("id", actor.Id);
            await cmd.ExecuteNonQueryAsync(ct);
            return Results.NoContent();
        });

        app.MapGet("/api/account/admin/usage", async (HttpContext http, int days, CancellationToken ct) =>
        {
            if ((await Actor(http, accounts, ct))?.Role != "admin") return Results.StatusCode(403);
            if (days is not (1 or 7 or 30)) return Results.BadRequest();
            await using var cmd = db.CreateCommand("""
                SELECT u.id,u.username,count(e.id),count(DISTINCT e.feature),max(e.at)
                FROM tily_users u LEFT JOIN aio_usage e ON e.user_id=u.id AND e.at>=@since
                WHERE u.role<>'admin' GROUP BY u.id ORDER BY max(e.at) DESC NULLS LAST,u.username;
                SELECT e.feature,count(*),count(DISTINCT e.user_id),max(e.at)
                FROM aio_usage e JOIN tily_users u ON u.id=e.user_id
                WHERE e.at>=@since AND u.role<>'admin' GROUP BY e.feature ORDER BY count(*) DESC,e.feature;
                """);
            cmd.Parameters.AddWithValue("since", DateTimeOffset.UtcNow.AddDays(-days));
            await using var reader = await cmd.ExecuteReaderAsync(ct);
            var users = new List<object>();
            var features = new List<object>();
            while (await reader.ReadAsync(ct))
                users.Add(new { id = reader.GetGuid(0), username = reader.GetString(1), visits = reader.GetInt64(2),
                    unique = reader.GetInt64(3), at = reader.IsDBNull(4) ? (DateTime?)null : reader.GetDateTime(4) });
            await reader.NextResultAsync(ct);
            while (await reader.ReadAsync(ct))
                features.Add(new { feature = reader.GetString(0), visits = reader.GetInt64(1),
                    unique = reader.GetInt64(2), at = reader.GetDateTime(3) });
            return Results.Ok(new { users, features });
        });

        app.MapGet("/api/account/admin/usage/history", async (HttpContext http, int days, Guid? user,
            string? feature, long? before, CancellationToken ct) =>
        {
            if ((await Actor(http, accounts, ct))?.Role != "admin") return Results.StatusCode(403);
            if (days is not (1 or 7 or 30) || (user is null) == (feature is null) ||
                (feature is not null && !Features.Contains(feature)) || before is <= 0) return Results.BadRequest();
            await using var cmd = db.CreateCommand("""
                SELECT e.id,e.at,u.username,e.feature,e.device,e.region,e.country,host(e.ip),e.source
                FROM aio_usage e JOIN tily_users u ON u.id=e.user_id
                WHERE u.role<>'admin' AND e.at>=@since AND e.id<@before
                  AND ((@feature='' AND e.user_id=@user) OR e.feature=@feature)
                ORDER BY e.id DESC LIMIT 51
                """);
            cmd.Parameters.AddWithValue("since", DateTimeOffset.UtcNow.AddDays(-days));
            cmd.Parameters.AddWithValue("before", before ?? long.MaxValue);
            cmd.Parameters.AddWithValue("user", user ?? Guid.Empty);
            cmd.Parameters.AddWithValue("feature", feature ?? "");
            await using var reader = await cmd.ExecuteReaderAsync(ct);
            var events = new List<object>();
            while (events.Count < 50 && await reader.ReadAsync(ct))
                events.Add(new { id = reader.GetInt64(0), at = reader.GetDateTime(1), username = reader.GetString(2),
                    feature = reader.GetString(3), device = reader.GetString(4), region = reader.GetString(5),
                    country = reader.GetString(6), ip = reader.IsDBNull(7) ? null : reader.GetString(7), source = reader.GetString(8) });
            return Results.Ok(new { events, more = await reader.ReadAsync(ct) });
        });
    }
}

internal sealed class UsageExpiry(NpgsqlDataSource db, ILogger<UsageExpiry> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromHours(1));
        while (await timer.WaitForNextTickAsync(ct))
        {
            try
            {
                await using var cmd = db.CreateCommand("DELETE FROM aio_usage WHERE at < now()-interval '30 days'");
                await cmd.ExecuteNonQueryAsync(ct);
            }
            catch (Exception e) when (!ct.IsCancellationRequested) { logger.LogWarning(e, "Usage cleanup failed"); }
        }
    }
}
