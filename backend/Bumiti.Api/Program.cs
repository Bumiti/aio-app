using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Npgsql;

var builder = WebApplication.CreateBuilder(args);
builder.WebHost.ConfigureKestrel(options => options.Limits.MaxRequestBodySize = 65_536);
var connectionString = builder.Configuration.GetConnectionString("Postgres")
    ?? throw new InvalidOperationException("Set ConnectionStrings__Postgres first.");
using var dataSource = NpgsqlDataSource.Create(connectionString);
var db = new ExpenseDatabase(dataSource);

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

var familyKey = ReadKey("Bumiti:FamilyKey", required: true)!;
var exportKey = ReadKey("Bumiti:ExportKey", required: false);
var app = builder.Build();
app.UseExceptionHandler(exceptionApp => exceptionApp.Run(context =>
    Results.Problem(statusCode: 500, title: "Không xử lý được yêu cầu.").ExecuteAsync(context)));
app.MapGet("/health", () => Results.Ok(new { status = "ok" }));
var api = app.MapGroup("/api/expenses");
api.AddEndpointFilter(async (ctx, next) =>
{
    var request = ctx.HttpContext.Request;
    var export = request.Path.Equals("/api/expenses/export", StringComparison.OrdinalIgnoreCase);
    var header = request.Headers.Authorization.ToString();
    var expected = export ? exportKey : familyKey;
    if (expected is null || !header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase) ||
        !CryptographicOperations.FixedTimeEquals(expected, Hash(header[7..])))
        return Results.Unauthorized();
    ctx.HttpContext.Response.Headers.CacheControl = "no-store";
    return await next(ctx);
});

api.MapGet("", async (DateOnly? from, DateOnly? to, CancellationToken ct) =>
    from > to ? Results.BadRequest() : Results.Ok(await db.List(from, to, ct)));

api.MapGet("/export", async (CancellationToken ct) => Results.Ok(await db.List(null, null, ct)));

api.MapPost("", async (Expense expense, CancellationToken ct) =>
{
    try
    {
        var saved = await db.Save(expense.Clean(), adding: true, ct);
        return saved ? Results.NoContent() : Results.Conflict();
    }
    catch (ValidationException error) { return Results.BadRequest(new { error = error.Message }); }
});

api.MapPut("/{id:guid}", async (Guid id, Expense expense, CancellationToken ct) =>
{
    if (expense.Id != id) return Results.BadRequest();
    try
    {
        var changed = await db.Save(expense.Clean(), adding: false, ct);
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
