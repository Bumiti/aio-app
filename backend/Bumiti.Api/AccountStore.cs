using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Identity;
using Npgsql;

internal record Account(Guid Id, string Username, string Role, bool Active,
    string DisplayName, string Email, string Bio, bool EmailVerified)
{
    internal bool IsGuest => Role == "guest";
}
internal record ProfileChange(string? DisplayName, string? Email, string? Bio)
{
    public ProfileChange Clean()
    {
        var name = DisplayName?.Trim();
        var email = Email?.Trim() ?? "";
        var bio = Bio?.Trim() ?? "";
        if (name is not { Length: >= 1 and <= 60 } || email.Length > 120 ||
            (email.Length > 0 && !new EmailAddressAttribute().IsValid(email)) || bio.Length > 240)
            throw new ValidationException("Invalid profile fields.");
        return new ProfileChange(name, email, bio);
    }
}
internal record AccountCredentials(string Username, string Password, bool? Remember = null);
internal record NewAccount(string Username, string Password, string Role);
internal record AccountChange(string Role, bool Active);
internal record PasswordChange(string Password);
internal record OwnPasswordChange(string CurrentPassword, string Password);

internal sealed partial class AccountStore(NpgsqlDataSource db)
{
    private static readonly PasswordHasher<string> Hasher = new();
    private static readonly string DummyHash = Hasher.HashPassword("", Convert.ToHexString(RandomNumberGenerator.GetBytes(32)));
    private static readonly Regex UsernameRule = new("^[A-Za-z0-9][A-Za-z0-9_.-]{2,31}$", RegexOptions.CultureInvariant);

    public static bool ValidUsername(string? value) => value is not null && UsernameRule.IsMatch(value);
    public static bool ValidPassword(string? value) => value is { Length: >= 12 and <= 128 };
    public static bool ValidRole(string? value) => value is "member" or "guest";

    public async Task Initialize(string? bumitPassword = null, string? lylyPassword = null, string? adminPassword = null)
    {
        await using var connection = await db.OpenConnectionAsync();
        await using var tx = await connection.BeginTransactionAsync();
        await using var command = new NpgsqlCommand("""
            SELECT pg_advisory_xact_lock(452030150);
            CREATE TABLE IF NOT EXISTS tily_users (
                id uuid PRIMARY KEY,
                username varchar(32) NOT NULL,
                normalized_username varchar(32) NOT NULL UNIQUE,
                password_hash text NOT NULL,
                role text NOT NULL,
                active boolean NOT NULL DEFAULT true
            );
            ALTER TABLE tily_users ADD COLUMN IF NOT EXISTS display_name varchar(60) NOT NULL DEFAULT '';
            ALTER TABLE tily_users ADD COLUMN IF NOT EXISTS email varchar(120) NOT NULL DEFAULT '';
            ALTER TABLE tily_users ADD COLUMN IF NOT EXISTS bio varchar(240) NOT NULL DEFAULT '';
            ALTER TABLE tily_users ADD COLUMN IF NOT EXISTS guest_enabled boolean NOT NULL DEFAULT false;
            ALTER TABLE tily_users DROP CONSTRAINT IF EXISTS tily_users_role_check;
            DO $migration$
            BEGIN
                IF NOT EXISTS (
                    SELECT 1 FROM pg_constraint WHERE conrelid = 'tily_users'::regclass
                        AND conname = 'tily_users_role_access_check'
                ) THEN
                    -- Legacy builds only recognize active. Guests stay disabled on those builds.
                    ALTER TABLE tily_users ADD CONSTRAINT tily_users_role_access_check
                        CHECK (role IN ('admin','member','guest') AND (role <> 'guest' OR NOT active));
                END IF;
            END
            $migration$;
            UPDATE tily_users SET username='Bumiti',normalized_username='BUMITI'
            WHERE normalized_username='BUMIT' AND NOT EXISTS (
                SELECT 1 FROM tily_users WHERE normalized_username='BUMITI'
            );
            CREATE TABLE IF NOT EXISTS tily_sessions (
                token_hash bytea PRIMARY KEY,
                user_id uuid NOT NULL REFERENCES tily_users(id),
                expires_at timestamptz NOT NULL
            );
            CREATE INDEX IF NOT EXISTS tily_sessions_user ON tily_sessions(user_id);
            """, connection, tx);
        await command.ExecuteNonQueryAsync();
        foreach (var (username, password, role) in new[]
        {
            ("Bumiti", bumitPassword, "member"),
            ("LyLy", lylyPassword, "member"),
            ("Admin", adminPassword, "admin")
        })
        {
            if (string.IsNullOrEmpty(password)) continue;
            if (!ValidPassword(password))
                throw new InvalidOperationException($"Initial password for {username} must have 12–128 characters.");
            await using var add = new NpgsqlCommand(InsertSql + " ON CONFLICT (normalized_username) DO NOTHING", connection, tx);
            AddAccountParameters(add, username, password, role);
            await add.ExecuteNonQueryAsync();
        }
        await using var restrict = new NpgsqlCommand("""
            ALTER TABLE tily_users ADD COLUMN IF NOT EXISTS verified_email text UNIQUE;
            DO $roles$ BEGIN
                IF NOT EXISTS (SELECT 1 FROM tily_users WHERE normalized_username='ADMIN' AND role='admin' AND active)
                    AND EXISTS (SELECT 1 FROM tily_users WHERE role='admin') THEN
                    RAISE EXCEPTION 'Provision the active Admin account before migration';
                END IF;
            END $roles$;
            DELETE FROM tily_sessions WHERE user_id IN (SELECT id FROM tily_users WHERE role='admin' AND normalized_username <> 'ADMIN');
            UPDATE tily_users SET role='member' WHERE role='admin' AND normalized_username <> 'ADMIN';
            """, connection, tx);
        await restrict.ExecuteNonQueryAsync();
        await tx.CommitAsync();
    }

    public async Task<(Account Account, string Token)?> Login(string username, string password, CancellationToken ct)
    {
        await using var connection = await db.OpenConnectionAsync(ct);
        await using var tx = await connection.BeginTransactionAsync(ct);
        Account? user = null;
        var hash = DummyHash;
        await using (var select = new NpgsqlCommand("""
            SELECT id,username,role,CASE WHEN role='guest' THEN guest_enabled ELSE active END,display_name,email,bio,verified_email IS NOT NULL,password_hash FROM tily_users
            WHERE normalized_username=@username OR (@username='BUMIT' AND normalized_username='BUMITI')
            ORDER BY (normalized_username=@username) DESC LIMIT 1 FOR SHARE
            """, connection, tx))
        {
            select.Parameters.AddWithValue("username", username.ToUpperInvariant());
            await using var reader = await select.ExecuteReaderAsync(ct);
            if (await reader.ReadAsync(ct))
            {
                user = Read(reader);
                hash = reader.GetString(8);
            }
        }
        var verified = Hasher.VerifyHashedPassword("", hash, password);
        if (verified == PasswordVerificationResult.Failed || user is not { Active: true }) return null;
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        await using var insert = new NpgsqlCommand("""
            DELETE FROM tily_sessions WHERE user_id=@id AND expires_at<=now();
            INSERT INTO tily_sessions(token_hash,user_id,expires_at)
            VALUES(@token,@id,now()+interval '30 days')
            """, connection, tx);
        insert.Parameters.AddWithValue("id", user.Id);
        insert.Parameters.AddWithValue("token", HashToken(token));
        await insert.ExecuteNonQueryAsync(ct);
        await tx.CommitAsync(ct);
        return (user, token);
    }

    public async Task<Account?> Authenticate(string? token, CancellationToken ct)
    {
        if (token is not { Length: 64 }) return null;
        await using var query = db.CreateCommand("""
            SELECT u.id,u.username,u.role,CASE WHEN u.role='guest' THEN u.guest_enabled ELSE u.active END,
                u.display_name,u.email,u.bio,u.verified_email IS NOT NULL
            FROM tily_sessions s JOIN tily_users u ON u.id=s.user_id
            WHERE s.token_hash=@token AND s.expires_at>now()
                AND CASE WHEN u.role='guest' THEN u.guest_enabled ELSE u.active END
            """);
        query.Parameters.AddWithValue("token", HashToken(token));
        await using var reader = await query.ExecuteReaderAsync(ct);
        return await reader.ReadAsync(ct) ? Read(reader) : null;
    }

    public async Task<Account?> SaveProfile(Guid id, ProfileChange profile, CancellationToken ct)
    {
        await using var update = db.CreateCommand("""
            UPDATE tily_users SET display_name=@name,email=coalesce(verified_email,@email),bio=@bio
            WHERE id=@id AND CASE WHEN role='guest' THEN guest_enabled ELSE active END
            RETURNING id,username,role,CASE WHEN role='guest' THEN guest_enabled ELSE active END,
                display_name,email,bio,verified_email IS NOT NULL
            """);
        update.Parameters.AddWithValue("id", id);
        update.Parameters.AddWithValue("name", profile.DisplayName!);
        update.Parameters.AddWithValue("email", profile.Email!);
        update.Parameters.AddWithValue("bio", profile.Bio!);
        await using var reader = await update.ExecuteReaderAsync(ct);
        return await reader.ReadAsync(ct) ? Read(reader) : null;
    }

    public async Task<bool> VerifyPassword(Guid id, string password, CancellationToken ct)
    {
        await using var query = db.CreateCommand("SELECT password_hash FROM tily_users WHERE id=@id AND CASE WHEN role='guest' THEN guest_enabled ELSE active END");
        query.Parameters.AddWithValue("id", id);
        var hash = await query.ExecuteScalarAsync(ct) as string;
        return hash is not null &&
            Hasher.VerifyHashedPassword("", hash, password) != PasswordVerificationResult.Failed;
    }

    public async Task Logout(string token, CancellationToken ct)
    {
        if (token.Length != 64) return;
        await using var command = db.CreateCommand("DELETE FROM tily_sessions WHERE token_hash=@token");
        command.Parameters.AddWithValue("token", HashToken(token));
        await command.ExecuteNonQueryAsync(ct);
    }

    public async Task<List<Account>> List(CancellationToken ct)
    {
        await using var query = db.CreateCommand("SELECT id,username,role,CASE WHEN role='guest' THEN guest_enabled ELSE active END,display_name,email,bio,verified_email IS NOT NULL FROM tily_users ORDER BY normalized_username");
        await using var reader = await query.ExecuteReaderAsync(ct);
        var users = new List<Account>();
        while (await reader.ReadAsync(ct)) users.Add(Read(reader));
        return users;
    }

    public async Task<bool> HasActiveAdmin()
    {
        await using var command = db.CreateCommand(
            "SELECT EXISTS (SELECT 1 FROM tily_users WHERE active AND role='admin')");
        return await command.ExecuteScalarAsync() is true;
    }

    public async Task<bool> Create(NewAccount user, CancellationToken ct)
    {
        await using var command = db.CreateCommand(InsertSql + " ON CONFLICT (normalized_username) DO NOTHING");
        AddAccountParameters(command, user.Username, user.Password, user.Role);
        return await command.ExecuteNonQueryAsync(ct) == 1;
    }

    public async Task<bool> Update(Guid actorId, Guid id, AccountChange change, CancellationToken ct)
    {
        // Serializes two admins trying to disable or demote each other.
        await using var connection = await db.OpenConnectionAsync(ct);
        await using var tx = await connection.BeginTransactionAsync(ct);
        await using var lockCommand = new NpgsqlCommand("SELECT pg_advisory_xact_lock(452030151)", connection, tx);
        await lockCommand.ExecuteNonQueryAsync(ct);
        await using var command = new NpgsqlCommand("""
            UPDATE tily_users u SET role=@role,active=(@role<>'guest' AND @active),guest_enabled=(@role='guest' AND @active)
            WHERE u.id=@id AND u.id<>@actor AND EXISTS (
                SELECT 1 FROM tily_users WHERE id=@actor AND active AND role='admin'
            )
            """, connection, tx);
        command.Parameters.AddWithValue("role", change.Role);
        command.Parameters.AddWithValue("active", change.Active);
        command.Parameters.AddWithValue("id", id);
        command.Parameters.AddWithValue("actor", actorId);
        var changed = await command.ExecuteNonQueryAsync(ct) == 1;
        if (changed) await Revoke(connection, tx, id, ct);
        await tx.CommitAsync(ct);
        return changed;
    }

    public async Task<bool> SetPassword(Guid id, string password, string? currentPassword, CancellationToken ct)
    {
        await using var connection = await db.OpenConnectionAsync(ct);
        await using var tx = await connection.BeginTransactionAsync(ct);
        if (currentPassword is not null)
        {
            await using var check = new NpgsqlCommand(
                "SELECT password_hash FROM tily_users WHERE id=@id AND CASE WHEN role='guest' THEN guest_enabled ELSE active END FOR UPDATE", connection, tx);
            check.Parameters.AddWithValue("id", id);
            var current = await check.ExecuteScalarAsync(ct) as string;
            if (current is null || Hasher.VerifyHashedPassword("", current, currentPassword) == PasswordVerificationResult.Failed)
                return false;
        }
        await using var update = new NpgsqlCommand(
            "UPDATE tily_users SET password_hash=@hash WHERE id=@id AND (@self OR verified_email IS NULL) AND (@self OR normalized_username<>'ADMIN')", connection, tx);
        update.Parameters.AddWithValue("self", currentPassword != null);
        update.Parameters.AddWithValue("hash", Hasher.HashPassword("", password));
        update.Parameters.AddWithValue("id", id);
        if (await update.ExecuteNonQueryAsync(ct) != 1) return false;
        await Revoke(connection, tx, id, ct);
        await tx.CommitAsync(ct);
        return true;
    }

    private static async Task Revoke(NpgsqlConnection connection, NpgsqlTransaction tx, Guid id, CancellationToken ct)
    {
        await using var command = new NpgsqlCommand("DELETE FROM tily_sessions WHERE user_id=@id", connection, tx);
        command.Parameters.AddWithValue("id", id);
        await command.ExecuteNonQueryAsync(ct);
    }

    private const string InsertSql = """
        INSERT INTO tily_users(id, username, normalized_username, password_hash, role, active, guest_enabled)
        VALUES (@id,@username,@normalized,@hash,@role,@role<>'guest',@role='guest')
        """;

    private static void AddAccountParameters(NpgsqlCommand command, string username, string password, string role)
    {
        command.Parameters.AddWithValue("id", Guid.NewGuid());
        command.Parameters.AddWithValue("username", username);
        command.Parameters.AddWithValue("normalized", username.ToUpperInvariant());
        command.Parameters.AddWithValue("hash", Hasher.HashPassword("", password));
        command.Parameters.AddWithValue("role", role);
    }

    private static Account Read(NpgsqlDataReader reader) =>
        new(reader.GetGuid(0), reader.GetString(1), reader.GetString(2), reader.GetBoolean(3),
            reader.GetString(4), reader.GetString(5), reader.GetString(6), reader.GetBoolean(7));

    private static byte[] HashToken(string token) => SHA256.HashData(Encoding.ASCII.GetBytes(token));
}
