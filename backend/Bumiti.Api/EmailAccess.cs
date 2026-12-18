using System.Net.Mail;
using System.Security.Cryptography;
using Npgsql;

internal record EmailRequest(string Email, string Purpose, string? Username, string? Password, string? Code);

internal sealed partial class AccountStore
{
    internal static bool Reserved(string? name) => name?.ToUpperInvariant() is "ADMIN" or "BUMIT" or "BUMITI" or "LYLY";

    internal void MapMail(WebApplication app)
    {
        var group = app.MapGroup("/api/account/email").RequireRateLimiting("account-email");
        group.MapPost("/{step}", async (string step, EmailRequest input, HttpContext http, IHttpClientFactory clients, CancellationToken ct) =>
        {
            var email = input.Email?.Trim().ToLowerInvariant();
            var purpose = input.Purpose;
            if (step is not ("send" or "confirm") || purpose is not ("register" or "reset" or "bind") ||
                email is not { Length: > 3 and <= 120 } || !MailAddress.TryCreate(email, out var parsed) ||
                parsed.Address != email || !parsed.Host.Contains('.')) return Results.BadRequest();
            var actor = purpose == "bind" ? await Authenticate(AccountEndpoints.Token(http.Request), ct) : null;
            if (purpose == "bind" && actor is null) return Results.Unauthorized();
            var scope = actor is null ? purpose : $"bind/{actor.Id}";
            if (step == "send")
            {
                var key = app.Configuration["Mail:ApiKey"];
                var from = app.Configuration["Mail:From"];
                var pickup = app.Environment.IsDevelopment() ? app.Configuration["Mail:PickupDirectory"] : null;
                if (pickup is null && (string.IsNullOrWhiteSpace(key) || string.IsNullOrWhiteSpace(from)))
                    return Results.StatusCode(503);
                var code = RandomNumberGenerator.GetInt32(100000000).ToString("D8");
                await using var issue = db.CreateCommand("""
                    INSERT INTO aio_codes(email,purpose,hash) VALUES(@email,@purpose,@hash)
                    ON CONFLICT(email,purpose) DO UPDATE SET hash=excluded.hash, created=now(), attempts=0
                    WHERE aio_codes.created < now()-interval '60 seconds'
                    """);
                issue.Parameters.AddWithValue("email", email);
                issue.Parameters.AddWithValue("purpose", scope);
                issue.Parameters.AddWithValue("hash", Hasher.HashPassword("", code));
                if (await issue.ExecuteNonQueryAsync(ct) == 0) return Results.StatusCode(429);
                var action = purpose switch { "reset" => "đặt lại mật khẩu", "bind" => "liên kết email", _ => "đăng ký" };
                if (pickup != null)
                {
                    Directory.CreateDirectory(pickup);
                    await File.WriteAllTextAsync(Path.Combine(pickup, $"{Guid.NewGuid()}.txt"), $"{email} {purpose} {code}", ct);
                }
                else
                {
                    using var request = new HttpRequestMessage(HttpMethod.Post, "https://api.resend.com/emails");
                    request.Headers.Authorization = new("Bearer", key);
                    request.Content = JsonContent.Create(new
                    {
                        from,
                        to = new[] { email },
                        subject = $"All in one · Mã {action}",
                        text = $"Mã {action} của bạn là {code}. Mã có hiệu lực 10 phút. Hãy giữ kín mã và bỏ qua nếu bạn không yêu cầu."
                    });
                    try
                    {
                        using var response = await clients.CreateClient("mail").SendAsync(request, ct);
                        if (!response.IsSuccessStatusCode) return Results.StatusCode(502);
                    }
                    catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { return Results.StatusCode(502); }
                }
                return Results.NoContent();
            }
            var username = input.Username?.Trim();
            if (!ValidPassword(input.Password) || input.Code is not { Length: 8 } ||
                (purpose == "register" && (Reserved(username) || !ValidUsername(username)))) return Results.BadRequest();
            await using var connection = await db.OpenConnectionAsync(ct);
            await using var tx = await connection.BeginTransactionAsync(ct);
            await using var attempt = new NpgsqlCommand("""
                UPDATE aio_codes SET attempts=attempts+1 WHERE email=@email AND purpose=@purpose
                AND created>now()-interval '10 minutes' AND attempts<5 RETURNING hash
                """, connection, tx);
            attempt.Parameters.AddWithValue("email", email);
            attempt.Parameters.AddWithValue("purpose", scope);
            var hash = await attempt.ExecuteScalarAsync(ct) as string;
            if (hash is null || Hasher.VerifyHashedPassword("", hash, input.Code) == Microsoft.AspNetCore.Identity.PasswordVerificationResult.Failed)
            {
                await tx.CommitAsync(ct);
                return Results.BadRequest();
            }
            await using var consume = new NpgsqlCommand("DELETE FROM aio_codes WHERE email=@email AND purpose=@purpose", connection, tx);
            consume.Parameters.AddWithValue("email", email);
            consume.Parameters.AddWithValue("purpose", scope);
            await consume.ExecuteNonQueryAsync(ct);
            try
            {
                if (purpose == "register")
                {
                    await using var add = new NpgsqlCommand(InsertSql, connection, tx);
                    AddAccountParameters(add, username!, input.Password!, "member");
                    await add.ExecuteNonQueryAsync(ct);
                    await Bind((Guid)add.Parameters["id"].Value!);
                }
                else if (purpose == "bind")
                {
                    await using var lookup = new NpgsqlCommand("SELECT password_hash FROM tily_users WHERE id=@id FOR UPDATE", connection, tx);
                    lookup.Parameters.AddWithValue("id", actor!.Id);
                    if (await lookup.ExecuteScalarAsync(ct) is not string passwordHash ||
                        Hasher.VerifyHashedPassword("", passwordHash, input.Password!) == Microsoft.AspNetCore.Identity.PasswordVerificationResult.Failed)
                    {
                        await tx.CommitAsync(ct);
                        return Results.BadRequest();
                    }
                    await Bind(actor.Id);
                }
                else
                {
                    await using var reset = new NpgsqlCommand("""
                        UPDATE tily_users SET password_hash=@hash WHERE verified_email=@email
                        AND (active OR guest_enabled AND role='guest') RETURNING id
                        """, connection, tx);
                    reset.Parameters.AddWithValue("email", email);
                    reset.Parameters.AddWithValue("hash", Hasher.HashPassword("", input.Password!));
                    if (await reset.ExecuteScalarAsync(ct) is not Guid id)
                    {
                        await tx.CommitAsync(ct);
                        return Results.BadRequest();
                    }
                    await Revoke(connection, tx, id, ct);
                }
                await tx.CommitAsync(ct);
                return Results.NoContent();
            }
            catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.UniqueViolation) { return Results.Conflict(); }

            async Task Bind(Guid id)
            {
                await using var set = new NpgsqlCommand("""
                    UPDATE tily_users SET email=@email,verified_email=@email WHERE id=@id;
                    DELETE FROM aio_codes WHERE email=@email AND purpose='reset';
                    """, connection, tx);
                set.Parameters.AddWithValue("id", id);
                set.Parameters.AddWithValue("email", email);
                await set.ExecuteNonQueryAsync(ct);
            }
        });
    }
}
