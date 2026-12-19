using Npgsql;
using static AccountEndpoints;

internal record Invite(string Username, string? Kind, string? Name);
internal record Sharing(bool Expenses, bool Notes, bool All);

internal static class Community
{
    // A different browser tab may have switched the shared login cookie.
    // This header can only reject a session, never grant access to another user.
    internal static bool SessionMatches(HttpRequest request, Account user) =>
        !request.Headers.TryGetValue("X-Aio-User", out var expected) ||
        (Guid.TryParse(expected, out var id) && id == user.Id);

    public static async Task Initialize(NpgsqlDataSource db)
    {
        await using var init = db.CreateCommand("""
            SELECT pg_advisory_xact_lock(26490002026);
            CREATE TABLE IF NOT EXISTS aio_codes(
                email text, purpose text, hash text NOT NULL, created timestamptz NOT NULL DEFAULT now(),
                attempts int NOT NULL DEFAULT 0, PRIMARY KEY(email,purpose));
            DELETE FROM aio_codes WHERE created<now()-interval '10 minutes';
            CREATE TABLE IF NOT EXISTS aio_circles(
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(), owner uuid NOT NULL REFERENCES tily_users,
                name text NOT NULL, kind text NOT NULL CHECK(kind IN ('couple','group')));
            CREATE TABLE IF NOT EXISTS aio_members(
                circle uuid REFERENCES aio_circles ON DELETE CASCADE, member uuid REFERENCES tily_users,
                accepted boolean NOT NULL DEFAULT false, expenses boolean NOT NULL DEFAULT false,
                notes boolean NOT NULL DEFAULT false, share_all boolean NOT NULL DEFAULT false,
                PRIMARY KEY(circle,member));
            CREATE INDEX IF NOT EXISTS aio_members_by_user ON aio_members(member);
            -- Keep the old tables as an offline archive. A tombstone is never overwritten.
            INSERT INTO aio_guest_expenses(guest_id,id,date,title,amount_vnd,category,book,shared,note,updated_at,deleted_at)
            SELECT u.id,e.id,e.date,e.title,e.amount_vnd,e.category,'bumiti',false,e.note,e.updated_at,e.deleted_at
            FROM expenses e JOIN tily_users u ON (e.book='bumiti' AND u.normalized_username='BUMITI')
                OR (e.book='baby' AND u.normalized_username='LYLY')
            ON CONFLICT DO NOTHING;
            INSERT INTO aio_guest_categories(guest_id,key,label,color,archived,icon)
            SELECT u.id,c.key,c.label,c.color,c.archived,c.icon FROM tily_categories c CROSS JOIN tily_users u
            WHERE u.normalized_username IN ('BUMITI','LYLY') ON CONFLICT DO NOTHING;
            """);
        await init.ExecuteNonQueryAsync();
        await CircleSpace.Init(db);
        await Daily.Init(db);
    }

    public static void Map(WebApplication app, AccountStore accounts, NpgsqlDataSource db, ExpenseDatabase ledger)
    {
        accounts.MapMail(app);
        Daily.Map(app, accounts, db);
        var group = app.MapGroup("/api/account/circles");
        group.AddEndpointFilter(async (c, next) =>
        {
            var http = c.HttpContext;
            var me = await accounts.Authenticate(Token(http.Request), http.RequestAborted);
            if (me is null || !SessionMatches(http.Request,me)) return Results.Unauthorized();
            if (me.IsGuest) return Results.StatusCode(403);
            http.Items[typeof(Account)] = me;
            return await next(c);
        });
        CircleSpace.Map(group, db);
        group.MapGet("", async (HttpContext http, CancellationToken ct) =>
        {
            await using var list = db.CreateCommand("""
                SELECT coalesce(json_agg(row_to_json(t) ORDER BY t.name),'[]')::text FROM (
                    SELECT c.id,c.kind,c.name,u.username AS creator,c.owner=@me AS owner,m.accepted,
                        m.expenses,m.notes,m.share_all AS "all",
                        CASE WHEN m.accepted THEN (
                            SELECT count(*) FROM aio_letters l WHERE l.circle=c.id AND l.recipient=@me
                            AND l.arrival<=now() AND l.opened IS NULL
                        ) ELSE 0 END AS unread,
                        CASE WHEN m.accepted THEN (SELECT json_agg(json_build_object('name',p.username,'accepted',n.accepted,
                            'id',p.id,'sharing',n.expenses) ORDER BY p.username)
                            FROM aio_members n JOIN tily_users p ON p.id=n.member WHERE n.circle=m.circle)
                        ELSE '[]'::json END AS members
                    FROM aio_members m JOIN aio_circles c ON c.id=m.circle JOIN tily_users u ON u.id=c.owner
                    WHERE m.member=@me
                ) t
                """);
            list.Parameters.AddWithValue("me", Current(http).Id);
            return Results.Content((string)(await list.ExecuteScalarAsync(ct))!, "application/json");
        });
        group.MapPost("", async (HttpContext http, Invite input, Guid? circle, CancellationToken ct) =>
        {
            var me = Current(http).Id;
            var name = input.Name?.Trim();
            if (!AccountStore.ValidUsername(input.Username?.Trim()) ||
                (circle is null && (input.Kind is not ("group" or "couple") || name is not { Length: >= 1 and <= 50 })))
                return Results.BadRequest();
            await using var conn = await db.OpenConnectionAsync(ct);
            await using var tx = await conn.BeginTransactionAsync(ct);
            if (circle is null)
            {
                await using var create = new NpgsqlCommand("INSERT INTO aio_circles(owner,name,kind) VALUES(@me,@name,@kind) RETURNING id", conn, tx);
                create.Parameters.AddWithValue("me", me);
                create.Parameters.AddWithValue("name", name!);
                create.Parameters.AddWithValue("kind", input.Kind!);
                circle = (Guid)(await create.ExecuteScalarAsync(ct))!;
                await using var join = new NpgsqlCommand("INSERT INTO aio_members(circle,member,accepted) VALUES(@id,@me,true)", conn, tx);
                join.Parameters.AddWithValue("id", circle.Value);
                join.Parameters.AddWithValue("me", me);
                await join.ExecuteNonQueryAsync(ct);
            }
            else
            {
                await using var canInvite = new NpgsqlCommand("SELECT 1 FROM aio_circles WHERE id=@id AND owner=@me AND kind='group' FOR UPDATE", conn, tx);
                canInvite.Parameters.AddWithValue("id", circle.Value);
                canInvite.Parameters.AddWithValue("me", me);
                if (await canInvite.ExecuteScalarAsync(ct) is null) return Results.StatusCode(403);
            }
            await using var invite = new NpgsqlCommand("""
                INSERT INTO aio_members(circle,member) SELECT @id,id FROM tily_users
                WHERE normalized_username=@username AND active AND id<>@me AND role IN ('member','admin') ON CONFLICT DO NOTHING
                """, conn, tx);
            invite.Parameters.AddWithValue("id", circle.Value);
            invite.Parameters.AddWithValue("me", me);
            invite.Parameters.AddWithValue("username", input.Username!.Trim().ToUpperInvariant());
            if (await invite.ExecuteNonQueryAsync(ct) == 0) return Results.Conflict();
            await tx.CommitAsync(ct);
            return Results.NoContent();
        }).RequireRateLimiting("account-login");
        group.MapPut("/{id:guid}", async (HttpContext http, Guid id, Sharing input, CancellationToken ct) =>
        {
            await using var save = db.CreateCommand("""
                UPDATE aio_members SET accepted=true, expenses=@expenses,notes=@notes,share_all=@all
                WHERE circle=@id AND member=@me
                """);
            save.Parameters.AddWithValue("me", Current(http).Id);
            save.Parameters.AddWithValue("id", id);
            save.Parameters.AddWithValue("expenses", input.Expenses);
            save.Parameters.AddWithValue("notes", input.Expenses && input.Notes);
            save.Parameters.AddWithValue("all", input.Expenses && input.All);
            return await save.ExecuteNonQueryAsync(ct) > 0 ? Results.NoContent() : Results.NotFound();
        });
        group.MapDelete("/{id:guid}", async (HttpContext http, Guid id, Guid? member, CancellationToken ct) =>
        {
            var me = Current(http).Id;
            await using var leave = db.CreateCommand("""
                DELETE FROM aio_circles c WHERE c.id=@id AND
                    ((owner=@me AND @target=@me) OR (kind='couple' AND EXISTS
                        (SELECT 1 FROM aio_members WHERE circle=c.id AND member=@me)));
                DELETE FROM aio_members m USING aio_circles c WHERE m.circle=c.id AND c.id=@id
                    AND m.member=@target AND (@target=@me OR c.owner=@me)
                """);
            leave.Parameters.AddWithValue("me", me);
            leave.Parameters.AddWithValue("id", id);
            leave.Parameters.AddWithValue("target", member ?? me);
            await leave.ExecuteNonQueryAsync(ct);
            return Results.NoContent();
        });
        group.MapGet("/{id:guid}/expenses", async (HttpContext http, Guid id, DateOnly month, CancellationToken ct) =>
        {
            if (month.Year is < 2000 or > 2100) return Results.BadRequest();
            var me = Current(http).Id;
            const string access = """
                FROM aio_members m JOIN tily_users u ON u.id=m.member AND u.active
                JOIN aio_members viewer ON viewer.circle=m.circle AND viewer.member=@me AND viewer.accepted
                """;
            await using var scope = db.CreateCommand("SELECT m.member " + access + " WHERE m.circle=@id AND m.accepted AND m.expenses");
            scope.Parameters.AddWithValue("me", me);
            scope.Parameters.AddWithValue("id", id);
            var owners = new List<Guid>();
            await using (var reader = await scope.ExecuteReaderAsync(ct))
                while (await reader.ReadAsync(ct)) owners.Add(reader.GetGuid(0));
            foreach (var owner in owners) await ledger.Generate(owner, ct);
            await using var shared = db.CreateCommand("""
                SELECT coalesce(json_agg(json_build_object('username',u.username,'date',e.date,'title',e.title,
                    'amount',e.amount_vnd,'note',CASE WHEN m.notes THEN e.note ELSE '' END) ORDER BY e.date DESC),'[]')::text
                """ + " " + access + """
                 JOIN aio_guest_expenses e ON e.guest_id=m.member
                WHERE m.circle=@id AND m.accepted AND m.expenses AND (e.shared OR m.share_all)
                    AND e.deleted_at IS NULL AND e.date>=@start AND e.date<@finish
                """);
            shared.Parameters.AddWithValue("me", me);
            shared.Parameters.AddWithValue("id", id);
            var start = new DateOnly(month.Year, month.Month, 1);
            shared.Parameters.AddWithValue("start", start);
            shared.Parameters.AddWithValue("finish", start.AddMonths(1));
            return Results.Content((string)(await shared.ExecuteScalarAsync(ct))!, "application/json");
        });
    }
}
