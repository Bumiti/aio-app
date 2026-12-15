internal static class AccountEndpoints
{
    private const string CookieName = "__Host-tily-account";
    private const string WebHeader = "X-Bumiti-Web";
    private static bool IsWeb(HttpRequest request) => request.Headers[WebHeader] == "1";

    public static string? Token(HttpRequest request)
    {
        if (IsWeb(request)) return request.Cookies[CookieName];
        var header = request.Headers.Authorization.ToString();
        return header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase) ? header[7..] : null;
    }

    public static void Map(WebApplication app, AccountStore store)
    {
        var account = app.MapGroup("/api/account");
        account.AddEndpointFilter(async (context, next) =>
        {
            context.HttpContext.Response.Headers.CacheControl = "no-store";
            return await next(context);
        });

        account.MapPost("/login", async (HttpContext context, AccountCredentials input, CancellationToken ct) =>
        {
            var username = input.Username?.Trim();
            if (!AccountStore.ValidUsername(username) || !AccountStore.ValidPassword(input.Password))
                return Results.Unauthorized();
            var login = await store.Login(username!, input.Password, ct);
            if (login is null) return Results.Unauthorized();
            var (user, token) = login.Value;
            if (IsWeb(context.Request))
            {
                var options = Cookie();
                options.MaxAge = TimeSpan.FromDays(30);
                context.Response.Cookies.Append(CookieName, token, options);
                return Results.Ok(new { user });
            }
            return Results.Ok(new { user, token });
        }).RequireRateLimiting("account-login");

        account.MapGet("/me", async (HttpRequest request, CancellationToken ct) =>
            await store.Authenticate(Token(request), ct) is { } user ? Results.Ok(user) : Results.Unauthorized());

        account.MapDelete("/session", async (HttpContext context, CancellationToken ct) =>
        {
            if (Token(context.Request) is { } token) await store.Logout(token, ct);
            if (IsWeb(context.Request)) context.Response.Cookies.Delete(CookieName, Cookie());
            return Results.NoContent();
        });

        account.MapPut("/password", async (HttpContext context, OwnPasswordChange input, CancellationToken ct) =>
        {
            var user = await store.Authenticate(Token(context.Request), ct);
            if (user is null) return Results.Unauthorized();
            if (!AccountStore.ValidPassword(input.Password) || !AccountStore.ValidPassword(input.CurrentPassword))
                return Results.BadRequest();
            if (!await store.SetPassword(user.Id, input.Password, input.CurrentPassword, ct))
                return Results.BadRequest();
            if (IsWeb(context.Request)) context.Response.Cookies.Delete(CookieName, Cookie());
            return Results.NoContent();
        }).RequireRateLimiting("account-login");

        var admin = account.MapGroup("/admin/users");
        admin.AddEndpointFilter(async (context, next) =>
        {
            var user = await store.Authenticate(Token(context.HttpContext.Request), context.HttpContext.RequestAborted);
            if (user is null) return Results.Unauthorized();
            if (user.Role != "admin") return Results.StatusCode(403);
            context.HttpContext.Items[typeof(Account)] = user;
            return await next(context);
        });

        admin.MapGet("", async (CancellationToken ct) => Results.Ok(await store.List(ct)));
        admin.MapPost("", async (NewAccount input, CancellationToken ct) =>
        {
            var username = input.Username?.Trim();
            if (!AccountStore.ValidUsername(username) || !AccountStore.ValidPassword(input.Password) || !AccountStore.ValidRole(input.Role))
                return Results.BadRequest();
            return await store.Create(input with { Username = username! }, ct) ? Results.NoContent() : Results.Conflict();
        });
        admin.MapPut("/{id:guid}", async (HttpContext context, Guid id, AccountChange change, CancellationToken ct) =>
        {
            if (!AccountStore.ValidRole(change.Role)) return Results.BadRequest();
            var actor = (Account)context.Items[typeof(Account)]!;
            if (actor.Id == id) return Results.Conflict();
            return await store.Update(actor.Id, id, change, ct) ? Results.NoContent() : Results.NotFound();
        });
        admin.MapPut("/{id:guid}/password", async (HttpContext context, Guid id, PasswordChange change, CancellationToken ct) =>
        {
            if (!AccountStore.ValidPassword(change.Password)) return Results.BadRequest();
            var actor = (Account)context.Items[typeof(Account)]!;
            if (id == actor.Id) return Results.Conflict();
            return await store.SetPassword(id, change.Password, null, ct) ? Results.NoContent() : Results.NotFound();
        });
    }

    private static CookieOptions Cookie() => new()
    {
        Path = "/",
        HttpOnly = true,
        Secure = true,
        SameSite = SameSiteMode.Strict,
    };
}
