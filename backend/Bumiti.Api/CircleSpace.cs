using Npgsql;
using static AccountEndpoints;

internal static class CircleSpace
{
    internal record Milestone(DateOnly Date);
    internal record Plan(string Title, DateOnly Date);
    internal record Letter(Guid Recipient, string Body, int Minutes);
    internal record Bill(Guid Id, string Title, DateOnly Date, long Amount, Guid Payer, Guid[] Participants, string? Note);

    public static async Task Init(NpgsqlDataSource db)
    {
        await using var cmd = db.CreateCommand("""
            SELECT pg_advisory_xact_lock(26490002026);
            ALTER TABLE aio_circles ADD COLUMN IF NOT EXISTS anniversary date;
            CREATE TABLE IF NOT EXISTS aio_plans(
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(), circle uuid NOT NULL REFERENCES aio_circles ON DELETE CASCADE,
                creator uuid NOT NULL REFERENCES tily_users, title varchar(100) NOT NULL, day date NOT NULL, done boolean NOT NULL DEFAULT false);
            CREATE INDEX IF NOT EXISTS plans_circle ON aio_plans(circle,day);
            CREATE TABLE IF NOT EXISTS aio_trips(
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(), circle uuid NOT NULL REFERENCES aio_circles ON DELETE CASCADE,
                creator uuid NOT NULL REFERENCES tily_users, title varchar(100) NOT NULL, day date NOT NULL);
            CREATE INDEX IF NOT EXISTS trips_circle ON aio_trips(circle,day);
            CREATE TABLE IF NOT EXISTS aio_bills(
                id uuid PRIMARY KEY,trip uuid NOT NULL REFERENCES aio_trips ON DELETE CASCADE,
                creator uuid NOT NULL REFERENCES tily_users, title varchar(100) NOT NULL,day date NOT NULL, amount bigint NOT NULL CHECK(amount>0),
                payer uuid NOT NULL REFERENCES tily_users, participants uuid[] NOT NULL CHECK(cardinality(participants)>0), note varchar(500) NOT NULL);
            CREATE INDEX IF NOT EXISTS bills_trip ON aio_bills(trip,day);
            CREATE TABLE IF NOT EXISTS aio_letters(
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(), circle uuid NOT NULL REFERENCES aio_circles ON DELETE CASCADE,
                sender uuid NOT NULL, recipient uuid NOT NULL, body varchar(4000) NOT NULL, sent timestamptz NOT NULL DEFAULT now(),
                arrival timestamptz NOT NULL, opened timestamptz,
                FOREIGN KEY(circle,sender) REFERENCES aio_members(circle,member) ON DELETE CASCADE,
                FOREIGN KEY(circle,recipient) REFERENCES aio_members(circle,member) ON DELETE CASCADE);
            CREATE INDEX IF NOT EXISTS letters_recipient ON aio_letters(circle,recipient,arrival);
            CREATE INDEX IF NOT EXISTS letters_sender ON aio_letters(circle,sender,sent);
            """);
        await cmd.ExecuteNonQueryAsync();
    }

    private static bool Valid(Plan p) => p.Title?.Trim().Length is >= 1 and <= 100 && p.Date.Year is >= 1900 and <= 2100;

    public static void Map(RouteGroupBuilder group, NpgsqlDataSource db)
    {
        var space = group.MapGroup("/{circle:guid}/space");
        // Recheck membership for every request including writes and downloads.
        // The row locks prevent a concurrent unlink from racing a write.
        space.AddEndpointFilter(async (ctx, next) =>
        {
            var http = ctx.HttpContext;
            var ct = http.RequestAborted;
            if (!Guid.TryParse(http.Request.RouteValues["circle"]?.ToString(), out var id)) return Results.NotFound();
            await using var conn = await db.OpenConnectionAsync(ct);
            await using var tx = await conn.BeginTransactionAsync(ct);
            await using var access = new NpgsqlCommand("""
                SELECT c.kind FROM aio_circles c JOIN aio_members m ON m.circle=c.id
                WHERE c.id=@circle AND m.member=@me AND m.accepted FOR KEY SHARE OF m,c
                """, conn, tx);
            access.Parameters.AddWithValue("circle", id);
            access.Parameters.AddWithValue("me", Current(http).Id);
            if (await access.ExecuteScalarAsync(ct) is not string kind) return Results.NotFound();
            http.Items[typeof(Workspace)] = new Workspace(conn, tx, id, Current(http).Id, kind, ct);
            var result = await next(ctx);
            await tx.CommitAsync(ct);
            return result;
        });
        static Workspace Open(HttpContext h) => (Workspace)h.Items[typeof(Workspace)]!;
        space.MapGet("", (HttpContext h, Guid circle) => Open(h).Read());
        space.MapPut("/anniversary", (HttpContext h, Milestone input) =>
        {
            var s = Open(h);
            return s.Kind != "couple" || input.Date.Year < 1900 || input.Date > DateOnly.FromDateTime(DateTime.UtcNow.AddHours(7))
                ? Bad() : s.Write("UPDATE aio_circles SET anniversary=@date WHERE id=@circle", ("date", input.Date));
        });
        space.MapPost("/plans", (HttpContext h, Plan input) =>
        {
            var s = Open(h);
            return !Valid(input) || s.Kind != "couple" ? Bad() :
                s.Write("INSERT INTO aio_plans(circle,creator,title,day) VALUES(@circle,@me,@title,@date)", ("title", input.Title.Trim()), ("date", input.Date));
        });
        space.MapPut("/plans/{id:guid}", (HttpContext h, Guid id, bool done) => Open(h).Write(
            "UPDATE aio_plans SET done=@done WHERE circle=@circle AND id=@id", ("id", id), ("done", done)));
        space.MapDelete("/plans/{id:guid}", (HttpContext h, Guid id) => Open(h).Write(
            "DELETE FROM aio_plans WHERE circle=@circle AND id=@id AND creator=@me", ("id", id)));
        space.MapPost("/trips", (HttpContext h, Plan input) =>
        {
            var s = Open(h);
            return !Valid(input) || s.Kind != "group" ? Bad() :
                s.Write("INSERT INTO aio_trips(circle,creator,title,day) VALUES(@circle,@me,@title,@date)", ("title", input.Title.Trim()), ("date", input.Date));
        });
        space.MapDelete("/trips/{id:guid}", (HttpContext h, Guid id) => Open(h).Write("""
            DELETE FROM aio_trips WHERE circle=@circle AND id=@id AND creator=@me
                AND NOT EXISTS(SELECT 1 FROM aio_bills WHERE trip=@id)
            """, ("id", id)));
        space.MapPost("/trips/{trip:guid}", (HttpContext h, Guid trip, Bill b) =>
        {
            var s = Open(h);
            if (s.Kind != "group" || b.Id == Guid.Empty || !Valid(new Plan(b.Title, b.Date)) || b.Amount is <= 0 or > 9999999999 ||
                b.Participants is not { Length: > 0 and <= 200 } || b.Participants.Distinct().Count() != b.Participants.Length ||
                b.Note?.Length > 500) return Bad();
            return s.Write("""
                INSERT INTO aio_bills(id,trip,creator,title,day,amount,payer,participants,note)
                SELECT @id,t.id,@me,@title,@date,@amount,@payer,@participants,@note FROM aio_trips t
                WHERE t.id=@trip AND t.circle=@circle AND NOT EXISTS (
                    SELECT 1 FROM unnest(array_append(@participants,@payer)) x
                    WHERE NOT EXISTS (SELECT 1 FROM aio_members m JOIN tily_users u ON u.id=m.member
                        WHERE m.circle=@circle AND m.member=x AND m.accepted AND u.active))
                ON CONFLICT(id) DO UPDATE SET title=excluded.title,day=excluded.day,amount=excluded.amount,payer=excluded.payer,
                    participants=excluded.participants,note=excluded.note WHERE aio_bills.creator=@me AND aio_bills.trip=@trip
                """, ("id", b.Id), ("trip", trip), ("title", b.Title.Trim()), ("date", b.Date), ("amount", b.Amount), ("payer", b.Payer),
                ("participants", b.Participants), ("note", b.Note?.Trim() ?? ""));
        });
        space.MapDelete("/bills/{id:guid}", (HttpContext h, Guid id) => Open(h).Write("""
            DELETE FROM aio_bills b USING aio_trips t WHERE t.circle=@circle AND b.trip=t.id AND b.id=@id AND b.creator=@me
            """, ("id", id)));
        space.MapPost("/letters", (HttpContext h, Letter l) =>
        {
            if (l.Body?.Trim().Length is not (>= 1 and <= 4000) || l.Minutes is not (1 or 60 or 1440 or 10080)) return Bad();
            return Open(h).Write("""
                INSERT INTO aio_letters(circle,sender,recipient,body,arrival)
                SELECT @circle,@me,m.member,@body,now()+make_interval(mins=>@minutes) FROM aio_members m JOIN tily_users u ON u.id=m.member
                WHERE m.circle=@circle AND m.accepted AND u.active AND m.member=@recipient AND m.member<>@me
                """, ("body", l.Body.Trim()), ("recipient", l.Recipient), ("minutes", l.Minutes));
        });
        space.MapPut("/letters/{id:guid}", (HttpContext h, Guid id) => Open(h).Write("""
            UPDATE aio_letters SET opened=coalesce(opened,now()) WHERE circle=@circle AND id=@id AND recipient=@me AND arrival<=now()
            """, ("id", id)));
    }

    private static Task<IResult> Bad() => Task.FromResult(Results.BadRequest());

    private sealed record Workspace(NpgsqlConnection Connection, NpgsqlTransaction Transaction, Guid Circle, Guid Me, string Kind, CancellationToken Ct)
    {
        private NpgsqlCommand Command(string sql)
        {
            var cmd = new NpgsqlCommand(sql, Connection, Transaction);
            cmd.Parameters.AddWithValue("circle", Circle);
            cmd.Parameters.AddWithValue("me", Me);
            return cmd;
        }
        public async Task<IResult> Write(string sql, params (string Key, object Value)[] values)
        {
            await using var cmd = Command(sql);
            foreach (var item in values) cmd.Parameters.AddWithValue(item.Key, item.Value);
            return await cmd.ExecuteNonQueryAsync(Ct) > 0 ? Results.NoContent() : Results.NotFound();
        }
        public async Task<IResult> Read()
        {
            await using var query = Command("""
                SELECT json_build_object('anniversary',anniversary,
                    'members',(SELECT json_object_agg(u.id,u.username) FROM aio_members m JOIN tily_users u ON m.member=u.id
                        WHERE circle=@circle AND accepted AND u.active),
                    'plans',ARRAY(SELECT row_to_json(p) FROM aio_plans p WHERE circle=@circle ORDER BY day,id),
                    'trips',ARRAY(SELECT json_build_object('id',t.id,'title',t.title,'day',t.day,'creator',t.creator,
                        'items',ARRAY(SELECT json_build_object('id',b.id,'title',b.title,'day',b.day,'creator',b.creator,
                            'note',b.note,'amount',b.amount,'payer',b.payer,'paidBy',u.username,'participants',b.participants,
                            'names',ARRAY(SELECT username FROM unnest(b.participants) WITH ORDINALITY x(uid,i)
                                JOIN tily_users p ON p.id=x.uid ORDER BY i))
                            FROM aio_bills b JOIN tily_users u ON u.id=b.payer WHERE b.trip=t.id ORDER BY b.day DESC,b.id))
                        FROM aio_trips t WHERE t.circle=@circle ORDER BY t.day DESC,t.id),
                    'letters',ARRAY(SELECT json_build_object('id',l.id,'sender',sender,'recipient',recipient,'sent',sent,
                        'arrival',arrival,'opened',opened,'body',CASE WHEN sender=@me OR arrival<=now() THEN body END)
                        FROM aio_letters l WHERE circle=@circle AND @me IN (sender,recipient) ORDER BY sent DESC)
                )::text FROM aio_circles WHERE id=@circle
                """);
            return Results.Content((string)(await query.ExecuteScalarAsync(Ct))!, "application/json");
        }
    }
}
