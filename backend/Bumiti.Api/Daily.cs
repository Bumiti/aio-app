using Npgsql;
using static AccountEndpoints;

internal static class Daily
{
    internal record Card(string Text, DateOnly? Day, int Revision);
    internal record Glass(int Ml);
    internal record Visibility(bool Enabled);
    internal record Check(bool Done, int Revision);

    public static async Task Init(NpgsqlDataSource db)
    {
        await using var cmd = db.CreateCommand("""
            SELECT pg_advisory_xact_lock(26490002026);
            ALTER TABLE aio_members ADD COLUMN IF NOT EXISTS water boolean NOT NULL DEFAULT false;
            CREATE TABLE IF NOT EXISTS aio_cards(
                id uuid PRIMARY KEY, creator uuid NOT NULL REFERENCES tily_users ON DELETE CASCADE,
                circle uuid REFERENCES aio_circles ON DELETE CASCADE,
                body varchar(3000) NOT NULL, day date, done boolean NOT NULL DEFAULT false,
                revision integer NOT NULL DEFAULT 1, changed timestamptz NOT NULL DEFAULT now());
            CREATE INDEX IF NOT EXISTS cards_person ON aio_cards(creator,day) WHERE circle IS NULL;
            CREATE INDEX IF NOT EXISTS cards_pair ON aio_cards(circle,day) WHERE circle IS NOT NULL;
            CREATE TABLE IF NOT EXISTS aio_water_goals(
                owner uuid PRIMARY KEY REFERENCES tily_users ON DELETE CASCADE,
                ml integer NOT NULL CHECK(ml BETWEEN 100 AND 10000));
            CREATE TABLE IF NOT EXISTS aio_glasses(
                id uuid PRIMARY KEY, owner uuid NOT NULL REFERENCES tily_users ON DELETE CASCADE,
                day date NOT NULL, recorded timestamptz NOT NULL DEFAULT now(),
                ml integer NOT NULL CHECK(ml BETWEEN 1 AND 2000));
            CREATE INDEX IF NOT EXISTS glasses_owner ON aio_glasses(owner,day);
            """);
        await cmd.ExecuteNonQueryAsync();
    }

    // A null scope always means the caller's own notebook. Never fall back from a failed couple lookup.
    private sealed record Scope(NpgsqlConnection Connection, NpgsqlTransaction Tx, Guid Me, Guid? Pair, CancellationToken Ct)
    {
        public NpgsqlCommand Query(string sql, params (string Name, object Value)[] values)
        {
            var cmd = new NpgsqlCommand(sql, Connection, Tx);
            cmd.Parameters.AddWithValue("me", Me);
            cmd.Parameters.AddWithValue("pair", NpgsqlTypes.NpgsqlDbType.Uuid, (object?)Pair ?? DBNull.Value);
            cmd.Parameters.AddWithValue("today", DateOnly.FromDateTime(DateTime.UtcNow.AddHours(7)));
            foreach (var (name, value) in values) cmd.Parameters.AddWithValue(name, value);
            return cmd;
        }

        public async Task<IResult> Read(string sql)
        {
            await using var cmd = Query(sql);
            return Results.Content((string)(await cmd.ExecuteScalarAsync(Ct))!, "application/json");
        }

        public async Task<IResult> Save(string sql, params (string Name, object Value)[] values)
        {
            await using var cmd = Query(sql, values);
            return await cmd.ExecuteNonQueryAsync(Ct) == 1 ? Results.NoContent() : Results.Conflict();
        }
    }

    private const string Visible = "circle IS NOT DISTINCT FROM @pair AND (@pair IS NOT NULL OR creator=@me)";
    private static Scope Open(HttpContext h) => (Scope)h.Items[typeof(Scope)]!;

    public static void Map(WebApplication app, AccountStore accounts, NpgsqlDataSource db)
    {
        var daily = app.MapGroup("/api/account/daily");
        daily.AddEndpointFilter(async (context, next) =>
        {
            var h = context.HttpContext;
            h.Response.Headers.CacheControl = "no-store";
            var ct = h.RequestAborted;
            var me = await accounts.Authenticate(Token(h.Request), ct);
            if (me is null || !Community.SessionMatches(h.Request,me)) return Results.Unauthorized();
            h.Items[typeof(Account)] = me;
            await using var conn = await db.OpenConnectionAsync(ct);
            await using var tx = await conn.BeginTransactionAsync(ct);
            Guid? pair = null;
            if (h.Request.Query.TryGetValue("circle", out var raw))
            {
                if (me.IsGuest || !Guid.TryParse(raw, out var id)) return Results.NotFound();
                await using var access = new NpgsqlCommand("""
                    SELECT m.member FROM aio_members m JOIN aio_circles c ON c.id=m.circle
                    JOIN tily_users u ON u.id=m.member
                    WHERE m.circle=@id AND c.kind='couple' AND m.accepted AND u.active AND u.role<>'guest'
                    ORDER BY m.member FOR KEY SHARE OF m,c
                    """,conn,tx);
                access.Parameters.AddWithValue("id", id);
                await using var reader = await access.ExecuteReaderAsync(ct);
                var users = new List<Guid>();
                while (await reader.ReadAsync(ct)) users.Add(reader.GetGuid(0));
                if (users.Count != 2 || !users.Contains(me.Id)) return Results.NotFound();
                pair = id;
            }
            h.Items[typeof(Scope)] = new Scope(conn, tx, me.Id, pair, ct);
            var result = await next(context);
            await tx.CommitAsync(ct);
            return result;
        });

        daily.MapGet("/cards", (HttpContext h, CancellationToken _) => Open(h).Read($"""
            SELECT json_build_object('cards',ARRAY(
                SELECT json_build_object('id',n.id,'text',body,'day',day,'done',done,'revision',revision,
                    'author',u.username,'mine',creator=@me,'changed',changed)
                FROM aio_cards n JOIN tily_users u ON u.id=creator WHERE {Visible}
                ORDER BY changed DESC,n.id))::text
            """));
        daily.MapPut("/cards/{id:guid}", async (HttpContext h, Guid id, Card card) =>
        {
            if (id == Guid.Empty || card.Text?.Trim().Length is not (>= 1 and <= 3000)
                || card.Day?.Year is < 1900 or > 2100 || card.Revision < 0) return Results.BadRequest();
            var s = Open(h);
            if (card.Revision == 0)
                return await s.Save("""
                    INSERT INTO aio_cards(id,creator,circle,body,day) VALUES(@id,@me,@pair,@text,@day::date)
                    ON CONFLICT DO NOTHING
                    """, ("id",id), ("text",card.Text.Trim()), ("day", (object?)card.Day ?? DBNull.Value));
            return await s.Save($"""
                UPDATE aio_cards SET body=@text,day=@day::date,revision=revision+1,changed=now()
                WHERE id=@id AND creator=@me AND revision=@rev AND {Visible}
                    AND (day IS NULL)=(@day::date IS NULL)
                """, ("id",id), ("text",card.Text.Trim()), ("day",(object?)card.Day ?? DBNull.Value), ("rev",card.Revision));
        });
        daily.MapPut("/cards/{id:guid}/done", (HttpContext h, Guid id, Check input) => Open(h).Save($"""
            UPDATE aio_cards SET done=@done,revision=revision+1,changed=now()
            WHERE id=@id AND day IS NOT NULL AND revision=@rev AND {Visible}
            """, ("id",id), ("done",input.Done), ("rev",input.Revision)));
        daily.MapDelete("/cards/{id:guid}", (HttpContext h, Guid id, int revision) => Open(h).Save($"""
            DELETE FROM aio_cards WHERE id=@id AND revision=@rev AND creator=@me AND {Visible}
            """, ("id",id), ("rev",revision)));

        daily.MapGet("/water", (HttpContext h, CancellationToken _) => Open(h).Read("""
            SELECT json_build_object('today',@today,
              'goal',coalesce((SELECT ml FROM aio_water_goals WHERE owner=@me),2000),
              'glasses',ARRAY(SELECT json_build_object('id',id,'ml',ml,'time',recorded) FROM aio_glasses
                WHERE owner=@me AND day=@today ORDER BY recorded DESC),
              'history',ARRAY(SELECT json_build_object('day',day,'ml',sum(ml)) FROM aio_glasses
                WHERE owner=@me AND day BETWEEN @today-6 AND @today GROUP BY day ORDER BY day DESC),
              'sharing',coalesce((SELECT water FROM aio_members WHERE circle=@pair AND member=@me),false),
              'partner',(SELECT json_build_object('id',member,'name',u.username,
                'goal',CASE WHEN water THEN coalesce(g.ml,2000) END,
                'total',CASE WHEN water THEN (SELECT coalesce(sum(ml),0) FROM aio_glasses WHERE owner=member AND day=@today) END)
                FROM aio_members m JOIN tily_users u ON u.id=m.member LEFT JOIN aio_water_goals g ON g.owner=m.member
                WHERE circle=@pair AND member<>@me AND accepted))::text
            """));
        daily.MapPut("/water/share", async (HttpContext h, Visibility input) =>
        {
            var s = Open(h);
            if (s.Pair == null) return Results.BadRequest();
            return await s.Save("UPDATE aio_members SET water=@flag WHERE member=@me AND circle=@pair", ("flag",input.Enabled));
        });
        daily.MapPut("/water/goal", async (HttpContext h, Glass input) =>
        {
            if (input.Ml is < 100 or > 10000) return Results.BadRequest();
            return await Open(h).Save("""
                INSERT INTO aio_water_goals(owner,ml) VALUES(@me,@ml)
                ON CONFLICT(owner) DO UPDATE SET ml=excluded.ml
                """, ("ml",input.Ml));
        });
        daily.MapPut("/water/{id:guid}", async (HttpContext h, Guid id, Glass input) =>
        {
            if (id == Guid.Empty || input.Ml is < 1 or > 2000) return Results.BadRequest();
            return await Open(h).Save("INSERT INTO aio_glasses(id,owner,day,ml) VALUES(@id,@me,@today,@ml) ON CONFLICT DO NOTHING",
                ("id",id), ("ml",input.Ml));
        });
        daily.MapDelete("/water/{id:guid}", (HttpContext h, Guid id) =>
            Open(h).Save("DELETE FROM aio_glasses WHERE id=@id AND owner=@me AND day=@today", ("id",id)));
    }
}
