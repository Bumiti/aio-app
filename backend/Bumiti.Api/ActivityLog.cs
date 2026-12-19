using System.Diagnostics;

internal static class ActivityLog
{
    private record Entry(DateTimeOffset At, string Method, string Route, int Status, long Ms, string? Username);

    public static void Install(WebApplication app)
    {
        var log = new Queue<Entry>();
        var active = new Dictionary<string, DateTimeOffset>();
        app.Use(async (http, next) =>
        {
            if (!http.Request.Path.StartsWithSegments("/api")) { await next(); return; }
            http.Response.Headers.CacheControl = "no-store";
            if (http.GetEndpoint()?.Metadata.GetMetadata<UsageMonitor.AggregateOnly>() != null)
            {
                await next();
                return;
            }
            var start = Stopwatch.GetTimestamp();
            var route = (http.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText ?? "unknown";
            var status = 500;
            try { await next(); status = http.Response.StatusCode; }
            finally
            {
                var now = DateTimeOffset.UtcNow;
                var user = http.Items[typeof(Account)] as Account;
                lock (log)
                {
                    if (user != null) active[user.Username] = now;
                    log.Enqueue(new(now, http.Request.Method, route, status, (long)Stopwatch.GetElapsedTime(start).TotalMilliseconds, user?.Username));
                    if (log.Count > 500) log.Dequeue();
                }
            }
        });
        app.MapGet("/api/account/admin/activity", async (HttpContext http, AccountStore store, CancellationToken ct) =>
        {
            var actor = await store.Authenticate(AccountEndpoints.Token(http.Request), ct);
            if (actor?.Role != "admin") return Results.StatusCode(403);
            http.Items[typeof(Account)] = actor;
            lock (log)
            {
                var since = DateTimeOffset.UtcNow.AddMinutes(-5);
                return Results.Ok(new
                {
                    logs = log.Reverse().ToArray(),
                    users = active.OrderByDescending(p => p.Value)
                    .Select(p => new { username = p.Key, at = p.Value, online = p.Value >= since }).ToArray()
                });
            }
        });
    }
}
