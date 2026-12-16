using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.RateLimiting;
using Npgsql;

var builder = WebApplication.CreateBuilder(args);
builder.WebHost.ConfigureKestrel(options => options.Limits.MaxRequestBodySize = 65_536);
var connectionString = builder.Configuration.GetConnectionString("Postgres")
    ?? throw new InvalidOperationException("Set ConnectionStrings__Postgres first.");
using var dataSource = NpgsqlDataSource.Create(connectionString);
var db = new ExpenseDatabase(dataSource);
var accounts = new AccountStore(dataSource);
var initialBumit = builder.Configuration["TiLy:InitialBumitPassword"];
var initialLyLy = builder.Configuration["TiLy:InitialLyLyPassword"];
var initialAdmin = builder.Configuration["TiLy:InitialAdminPassword"];

if (args is ["--init-users"])
{
    await accounts.Initialize(initialBumit, initialLyLy, initialAdmin);
    Console.WriteLine("TiLy accounts are ready. Existing accounts were preserved.");
    return;
}

if (args is ["--init-db"])
{
    await db.Init();
    Console.WriteLine("Schema ready.");
    return;
}
if (args is ["--import", var seedPath])
{
    await using var stream = File.OpenRead(seedPath);
    var expenses = await JsonSerializer.DeserializeAsync<List<Expense>>(stream, JsonSerializerOptions.Web)
        ?? throw new InvalidDataException("The seed file must contain an array of expenses.");
    var clean = expenses.Select(expense => expense.Clean()).ToArray();
    if (clean.Select(expense => expense.Id).Distinct().Count() != clean.Length)
        throw new InvalidDataException("Duplicate expense IDs in the seed file.");
    await db.Init();
    var added = await db.Import(clean);
    Console.WriteLine($"Imported {added} of {clean.Length}. Existing or previously deleted IDs were skipped.");
    return;
}

var requireAccounts = builder.Configuration.GetValue("TiLy:RequireUserAuth", true);
var familyKey = ReadKey("Bumiti:FamilyKey", required: !requireAccounts);
var exportKey = ReadKey("Bumiti:ExportKey", required: false);
builder.Services.AddHttpClient<YouTubeMetadata>(client =>
{
    client.BaseAddress = new Uri("https://www.youtube.com/");
    client.Timeout = TimeSpan.FromSeconds(8);
    client.MaxResponseContentBufferSize = 32 * 1024;
}).ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler { AllowAutoRedirect = false });
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddFixedWindowLimiter("account-login", policy =>
    {
        policy.PermitLimit = 20;
        policy.Window = TimeSpan.FromMinutes(1);
        policy.QueueLimit = 0;
    });
});
await accounts.Initialize(initialBumit, initialLyLy, initialAdmin);
await db.Init();
if (requireAccounts && !await accounts.HasActiveAdmin())
    throw new InvalidOperationException("Provision an active TiLy admin before requiring user authentication.");
var app = builder.Build();
app.UseExceptionHandler(exceptionApp => exceptionApp.Run(context =>
    Results.Problem(statusCode: 500, title: "Không xử lý được yêu cầu.").ExecuteAsync(context)));
app.UseDefaultFiles();
app.UseStaticFiles(new StaticFileOptions
{
    OnPrepareResponse = context => context.Context.Response.Headers.CacheControl = "no-cache"
});
app.UseRateLimiter();
app.MapGet("/health", () => Results.Ok(new { status = "ok" }));
AccountEndpoints.Map(app, accounts, db);
FamilyWebSession? webSession = null;
if (!requireAccounts && familyKey is not null)
{
    webSession = new FamilyWebSession(familyKey);
    webSession.Map(app);
}
app.MapGet("/api/expenses/export", async (HttpContext context, CancellationToken ct) =>
{
    context.Response.Headers.CacheControl = "no-store";
    return FamilyWebSession.MatchesBearer(context.Request, exportKey)
        ? Results.Ok(await db.List(null, null, ct))
        : Results.Unauthorized();
});
var api = app.MapGroup("/api/expenses");
api.AddEndpointFilter(async (ctx, next) =>
{
    var request = ctx.HttpContext.Request;
    ctx.HttpContext.Response.Headers.CacheControl = "no-store";
    var legacy = !requireAccounts && (FamilyWebSession.MatchesBearer(request, familyKey)
        || webSession?.IsAuthenticated(request) == true);
    if (!legacy && await accounts.Authenticate(AccountEndpoints.Token(request),
            ctx.HttpContext.RequestAborted) is null)
        return Results.Unauthorized();
    return await next(ctx);
});

api.MapGet("", async (DateOnly? from, DateOnly? to, bool? catalog, CancellationToken ct) =>
{
    if (from > to) return Results.BadRequest();
    var rows = await db.List(from, to, ct);
    return Results.Ok(catalog == true ? rows : rows.Select(e => Expense.IsCustom(e.Category)
        ? e with { Category = "other" } : e));
});

api.MapPost("", async (Expense expense, CancellationToken ct) =>
{
    try
    {
        var clean = expense.Clean();
        if (!await db.HasCategory(clean.Category, ct)) return Results.BadRequest();
        var saved = await db.Save(clean, adding: true, ct);
        return saved ? Results.NoContent() : Results.Conflict();
    }
    catch (ValidationException error) { return Results.BadRequest(new { error = error.Message }); }
});

api.MapPut("/{id:guid}", async (Guid id, Expense expense, bool? catalog, CancellationToken ct) =>
{
    if (expense.Id != id) return Results.BadRequest();
    try
    {
        var clean = expense.Clean();
        if (!await db.HasCategory(clean.Category, ct)) return Results.BadRequest();
        var changed = await db.Save(clean, adding: false, ct,
            preserveCustom: catalog != true && clean.Category == "other");
        return changed ? Results.NoContent() : Results.NotFound();
    }
    catch (ValidationException error) { return Results.BadRequest(new { error = error.Message }); }
});

api.MapDelete("/{id:guid}", async (Guid id, CancellationToken ct) =>
{
    await db.Remove(id, ct);
    return Results.NoContent();
});

await app.RunAsync();

byte[]? ReadKey(string name, bool required)
{
    var value = builder.Configuration[name];
    if (string.IsNullOrWhiteSpace(value) && !required) return null;
    if (value is null || value.Length < 32 || value.Any(char.IsWhiteSpace))
        throw new InvalidOperationException($"Set {name.Replace(":", "__")} to a random key of at least 32 characters.");
    return Hash(value);
}
static byte[] Hash(string value) => SHA256.HashData(Encoding.UTF8.GetBytes(value));
