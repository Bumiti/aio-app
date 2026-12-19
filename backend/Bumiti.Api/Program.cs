using System.ComponentModel.DataAnnotations;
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
string? InitialPassword(string account) =>
    builder.Configuration[$"AllInOne:Initial{account}Password"] ??
    builder.Configuration[$"TiLy:Initial{account}Password"];
var initialBumit = InitialPassword("Bumit");
var initialLyLy = InitialPassword("LyLy");
var initialAdmin = InitialPassword("Admin");

if (args is ["--init-users"])
{
    await accounts.Initialize(initialBumit, initialLyLy, initialAdmin);
    Console.WriteLine("All in one accounts are ready. Existing accounts were preserved.");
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

builder.Services.AddHttpClient("mail", c =>
{
    c.Timeout = TimeSpan.FromSeconds(20);
    c.MaxResponseContentBufferSize = 64 * 1024;
}).RemoveAllLoggers().ConfigurePrimaryHttpMessageHandler(() =>
    new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false });
builder.Services.AddSingleton(accounts);
builder.Services.AddSingleton(dataSource);
builder.Services.AddHostedService<UsageExpiry>();
builder.Services.AddSingleton<YouTubeAudio>();
builder.Services.AddSingleton<MediaConverter>();
builder.Services.AddHttpClient("converter").RemoveAllLoggers()
    .ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false });
builder.Services.AddHttpClient("weather", c => c.Timeout = TimeSpan.FromSeconds(7)).RemoveAllLoggers();
builder.Services.AddMemoryCache();
builder.Services.AddHttpClient<YouTubeMetadata>(client =>
{
    client.BaseAddress = new Uri("https://www.youtube.com/");
    client.Timeout = TimeSpan.FromSeconds(8);
    client.MaxResponseContentBufferSize = 32 * 1024;
}).ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler { AllowAutoRedirect = false });
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddFixedWindowLimiter("feature-counts", policy =>
    {
        policy.PermitLimit = 600;
        policy.Window = TimeSpan.FromMinutes(1);
        policy.QueueLimit = 0;
    });
    options.AddFixedWindowLimiter("account-login", policy =>
    {
        policy.PermitLimit = 20;
        policy.Window = TimeSpan.FromMinutes(1);
        policy.QueueLimit = 0;
    });
    options.AddFixedWindowLimiter("account-email", policy =>
    {
        policy.PermitLimit = 24;
        policy.Window = TimeSpan.FromMinutes(1);
        policy.QueueLimit = 0;
    });
    options.AddFixedWindowLimiter("weather", policy =>
    {
        policy.PermitLimit = 60;
        policy.Window = TimeSpan.FromMinutes(1);
        policy.QueueLimit = 0;
    });
    options.AddFixedWindowLimiter("music-download", policy =>
    {
        policy.PermitLimit = 8;
        policy.Window = TimeSpan.FromMinutes(1);
        policy.QueueLimit = 0;
    });
});
await accounts.Initialize(initialBumit, initialLyLy, initialAdmin);
await db.Init();
if (!await accounts.HasActiveAdmin())
    throw new InvalidOperationException("Provision an active All in one administrator before starting the service.");
await Community.Initialize(dataSource);
await UsageMonitor.Initialize(dataSource);
var app = builder.Build();
app.UseExceptionHandler(exceptionApp => exceptionApp.Run(context =>
    Results.Problem(statusCode: 500, title: "Không xử lý được yêu cầu.").ExecuteAsync(context)));
app.UseDefaultFiles();
app.UseStaticFiles(new StaticFileOptions
{
    OnPrepareResponse = context => context.Context.Response.Headers.CacheControl = "no-cache"
});
ActivityLog.Install(app);
UsageMonitor.Map(app, accounts, dataSource);
app.UseRateLimiter();
app.MapGet("/health", () => Results.Ok(new { status = "ok" }));
AccountEndpoints.Map(app, accounts, db);
Community.Map(app, accounts, dataSource, db);
Forecast.Map(app, accounts);
app.MapGet("/api/expenses/export", () => Results.StatusCode(410));
var api = app.MapGroup("/api/expenses");
api.AddEndpointFilter(async (ctx, next) =>
{
    var context = ctx.HttpContext;
    context.Response.Headers.CacheControl = "no-store";
    var account = await accounts.Authenticate(AccountEndpoints.Token(context.Request), context.RequestAborted);
    if (account is null) return Results.Unauthorized();
    context.Items[typeof(Account)] = account;
    return await next(ctx);
});

api.MapGet("", async (HttpContext context, DateOnly? from, DateOnly? to, bool? catalog, CancellationToken ct) =>
{
    if (from > to) return Results.BadRequest();
    var rows = await db.List(AccountEndpoints.Current(context).Id, from, to, ct);
    return Results.Ok(catalog == true ? rows : rows.Select(e => Expense.IsCustom(e.Category)
        ? e with { Category = "other" } : e));
});

api.MapPost("", async (HttpContext context, Expense expense, CancellationToken ct) =>
{
    try
    {
        var account = AccountEndpoints.Current(context);
        var clean = CleanForAccount(expense, account);
        if (!await db.HasCategory(account.Id, clean.Category, ct)) return Results.BadRequest();
        var saved = await db.Save(account.Id, clean, adding: true, ct);
        return saved ? Results.NoContent() : Results.Conflict();
    }
    catch (ValidationException error) { return Results.BadRequest(new { error = error.Message }); }
});

api.MapPut("/{id:guid}", async (HttpContext context, Guid id, Expense expense, bool? catalog, CancellationToken ct) =>
{
    if (expense.Id != id) return Results.BadRequest();
    try
    {
        var account = AccountEndpoints.Current(context);
        var clean = CleanForAccount(expense, account);
        if (!await db.HasCategory(account.Id, clean.Category, ct)) return Results.BadRequest();
        var changed = await db.Save(account.Id, clean, adding: false, ct,
            preserveCustom: catalog != true && clean.Category == "other");
        return changed ? Results.NoContent() : Results.NotFound();
    }
    catch (ValidationException error) { return Results.BadRequest(new { error = error.Message }); }
});

api.MapDelete("/{id:guid}", async (HttpContext context, Guid id, CancellationToken ct) =>
{
    await db.Remove(AccountEndpoints.Current(context).Id, id, ct);
    return Results.NoContent();
});

await app.RunAsync();

static Expense CleanForAccount(Expense input, Account account)
{
    var expense = input.Clean();
    return expense with { Book = "bumiti", Shared = !account.IsGuest && expense.Shared };
}
