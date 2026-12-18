using System.ComponentModel.DataAnnotations;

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

    public static Account Current(HttpContext context) => (Account)context.Items[typeof(Account)]!;

    public static void Map(WebApplication app, AccountStore store, ExpenseDatabase expenses)
    {
        async Task<Account?> Auth(HttpRequest request, CancellationToken ct)
        {
            var user = await store.Authenticate(Token(request), ct);
            if (user != null) request.HttpContext.Items[typeof(Account)] = user;
            return user;
        }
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
            context.Items[typeof(Account)] = user;
            if (IsWeb(context.Request))
            {
                var options = Cookie();
                if (input.Remember != false) options.MaxAge = TimeSpan.FromDays(30);
                context.Response.Cookies.Append(CookieName, token, options);
                return Results.Ok(new { user });
            }
            return Results.Ok(new { user, token });
        }).RequireRateLimiting("account-login");

        account.MapGet("/me", async (HttpRequest request, CancellationToken ct) =>
            await Auth(request, ct) is { } user ? Results.Ok(user) : Results.Unauthorized());

        account.MapPut("/me", async (HttpRequest request, ProfileChange input, CancellationToken ct) =>
        {
            var user = await Auth(request, ct);
            if (user is null) return Results.Unauthorized();
            try
            {
                var saved = await store.SaveProfile(user.Id, input.Clean(), ct);
                return saved is null ? Results.Unauthorized() : Results.Ok(saved);
            }
            catch (ValidationException) { return Results.BadRequest(); }
        });

        account.MapPost("/verify", async (HttpRequest request, PasswordChange input, CancellationToken ct) =>
        {
            var user = await Auth(request, ct);
            if (user is null) return Results.Unauthorized();
            return AccountStore.ValidPassword(input.Password) &&
                await store.VerifyPassword(user.Id, input.Password, ct)
                ? Results.NoContent() : Results.StatusCode(403);
        }).RequireRateLimiting("account-login");

        account.MapGet("/youtube/{id}", async (
            string id, HttpRequest request, YouTubeMetadata youtube, CancellationToken ct) =>
        {
            if (await Auth(request, ct) is null) return Results.Unauthorized();
            if (!YouTubeMetadata.ValidId(id)) return Results.BadRequest();
            try
            {
                var preview = await youtube.Fetch(id, ct);
                return preview is null ? Results.NotFound() : Results.Ok(preview);
            }
            catch (HttpRequestException) { return Results.StatusCode(502); }
            catch (OperationCanceledException) when (!ct.IsCancellationRequested) { return Results.StatusCode(504); }
            catch (System.Text.Json.JsonException) { return Results.StatusCode(502); }
        });

        account.MapGet("/youtube/{id}/{format}", async (
            string id, string format, HttpContext context, YouTubeAudio audio, MediaConverter converter, CancellationToken ct) =>
        {
            if (await Auth(context.Request, ct) is null)
                return Results.Unauthorized();
            if (!YouTubeMetadata.ValidId(id)) return Results.BadRequest();
            if (format is not ("mp3" or "mp4")) return Results.BadRequest();
            var media = await converter.Download(id, format, ct);
            if (media != null) return media;
            return await audio.Download(id, context, ct, format);
        }).RequireRateLimiting("music-download");

        var categories = account.MapGroup("/categories");
        categories.AddEndpointFilter(async (context, next) =>
        {
            var http = context.HttpContext;
            var user = await store.Authenticate(Token(http.Request), http.RequestAborted);
            if (user is null) return Results.Unauthorized();
            http.Items[typeof(Account)] = user;
            return await next(context);
        });
        categories.MapGet("", async (HttpContext context, CancellationToken ct) =>
            Results.Ok(await expenses.Categories(Current(context).Id, ct)));
        categories.MapPut("/{key}", async (HttpContext context, string key, CategoryChange input, CancellationToken ct) =>
        {
            var label = input.Label?.Trim();
            if (!Expense.ValidCategory(key) || label is not { Length: >= 1 and <= 40 } ||
                input.Color is not { Length: 6 } color || !color.All(Uri.IsHexDigit) ||
                !CategoryLabel.ValidIcon(input.Icon))
                return Results.BadRequest();
            var category = new CategoryLabel(key, label, color.ToUpperInvariant(), input.Archived, input.Icon);
            return Results.Ok(await expenses.SaveCategory(Current(context).Id, category, ct));
        });

        account.MapDelete("/session", async (HttpContext context, CancellationToken ct) =>
        {
            if (Token(context.Request) is { } token) await store.Logout(token, ct);
            if (IsWeb(context.Request)) context.Response.Cookies.Delete(CookieName, Cookie());
            return Results.NoContent();
        });

        account.MapPut("/password", async (HttpContext context, OwnPasswordChange input, CancellationToken ct) =>
        {
            var user = await Auth(context.Request, ct);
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
            if (AccountStore.Reserved(username) || !AccountStore.ValidUsername(username) || !AccountStore.ValidPassword(input.Password) || !AccountStore.ValidRole(input.Role))
                return Results.BadRequest();
            return await store.Create(input with { Username = username! }, ct) ? Results.NoContent() : Results.Conflict();
        });
        admin.MapPut("/{id:guid}", async (HttpContext context, Guid id, AccountChange change, CancellationToken ct) =>
        {
            if (!AccountStore.ValidRole(change.Role)) return Results.BadRequest();
            var actor = Current(context);
            if (actor.Id == id) return Results.Conflict();
            return await store.Update(actor.Id, id, change, ct) ? Results.NoContent() : Results.NotFound();
        });
        admin.MapPut("/{id:guid}/password", async (HttpContext context, Guid id, PasswordChange change, CancellationToken ct) =>
        {
            if (!AccountStore.ValidPassword(change.Password)) return Results.BadRequest();
            var actor = Current(context);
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
