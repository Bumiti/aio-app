using Npgsql;

internal sealed class ExpenseDatabase(NpgsqlDataSource db)
{
    public async Task Init(CancellationToken ct = default)
    {
        await using var connection = await db.OpenConnectionAsync(ct);
        await using var transaction = await connection.BeginTransactionAsync(ct);
        await using var command = new NpgsqlCommand("""
            SELECT pg_advisory_xact_lock(26490002026);
            CREATE TABLE IF NOT EXISTS expenses (
                id uuid PRIMARY KEY,
                date date NOT NULL,
                title varchar(120) NOT NULL,
                amount_vnd bigint NOT NULL CHECK (amount_vnd BETWEEN 1 AND 9999999999),
                category text NOT NULL,
                book text NOT NULL CHECK (book IN ('bumiti', 'baby')),
                shared boolean NOT NULL,
                note varchar(500) NOT NULL,
                updated_at timestamptz NOT NULL DEFAULT now(),
                deleted_at timestamptz
            );
            CREATE TABLE IF NOT EXISTS tily_categories (
                key varchar(43) PRIMARY KEY,
                label varchar(40) NOT NULL,
                color varchar(6) NOT NULL,
                archived boolean NOT NULL DEFAULT false
            );
            CREATE TABLE IF NOT EXISTS aio_guest_expenses (
                LIKE expenses INCLUDING DEFAULTS INCLUDING CONSTRAINTS,
                guest_id uuid NOT NULL,
                PRIMARY KEY (guest_id,id)
            );
            CREATE TABLE IF NOT EXISTS aio_guest_categories (
                LIKE tily_categories INCLUDING DEFAULTS INCLUDING CONSTRAINTS,
                guest_id uuid NOT NULL,
                PRIMARY KEY (guest_id,key)
            );
            ALTER TABLE tily_categories ADD COLUMN IF NOT EXISTS icon varchar(16);
            ALTER TABLE aio_guest_categories ADD COLUMN IF NOT EXISTS icon varchar(16);
            ALTER TABLE expenses ADD COLUMN IF NOT EXISTS recurrence text NOT NULL DEFAULT 'none';
            ALTER TABLE aio_guest_expenses ADD COLUMN IF NOT EXISTS recurrence text NOT NULL DEFAULT 'none';
            ALTER TABLE aio_guest_expenses ADD COLUMN IF NOT EXISTS generated_until date;
            CREATE INDEX IF NOT EXISTS aio_guest_expenses_date
                ON aio_guest_expenses(guest_id,date DESC,updated_at DESC,id) WHERE deleted_at IS NULL;
            CREATE INDEX IF NOT EXISTS expenses_active_date
                ON expenses (date DESC, updated_at DESC, id) WHERE deleted_at IS NULL;
            """, connection, transaction);
        await command.ExecuteNonQueryAsync(ct);
        await transaction.CommitAsync(ct);
    }

    // Anchor each month to the original day (Jan 31 -> Feb 28 -> Mar 31).
    // Lock templates and advance the watermark in the same statement as the insert.
    public async Task Generate(Guid owner, CancellationToken ct)
    {
        await using var command = db.CreateCommand("""
            WITH due AS MATERIALIZED (
                SELECT *, (now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date today
                FROM aio_guest_expenses WHERE guest_id=@owner AND recurrence <> 'none'
                AND deleted_at IS NULL AND greatest(date,generated_until) < (now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
                ORDER BY id FOR UPDATE
            ), periods AS (
                SELECT *, CASE recurrence WHEN 'daily' THEN interval '1 day' WHEN 'weekly' THEN interval '7 days'
                    ELSE interval '1 month' END AS step FROM due
            ), occurrences AS (
                SELECT p.*, (p.date + step * n)::date AS day
                FROM periods p CROSS JOIN LATERAL generate_series(
                    greatest(1, ((coalesce(generated_until,date) - date) /
                      CASE recurrence WHEN 'daily' THEN 1 WHEN 'weekly' THEN 7 ELSE 31 END)),
                    (today-date) / CASE recurrence WHEN 'daily' THEN 1 WHEN 'weekly' THEN 7 ELSE 28 END + 1
                ) n
            ), saved AS (
                INSERT INTO aio_guest_expenses(guest_id,id,date,title,amount_vnd,category,book,shared,note)
                SELECT guest_id,md5(id::text || ':' || (day-date '2000-01-01')::text)::uuid,day,title,amount_vnd,category,book,shared,note
                FROM occurrences WHERE day>greatest(date,generated_until) AND day<=today
                ON CONFLICT DO NOTHING
            )
            UPDATE aio_guest_expenses e SET generated_until=d.today FROM due d
            WHERE e.guest_id=d.guest_id AND e.id=d.id
            """);
        command.Parameters.AddWithValue("owner", owner);
        await command.ExecuteNonQueryAsync(ct);
    }

    public async Task<List<Expense>> List(Guid? guestId, DateOnly? from, DateOnly? to, CancellationToken ct)
    {
        if (guestId is Guid owner) await Generate(owner, ct);
        await using var command = ScopedCommand(guestId, """
            SELECT id, date, title, amount_vnd, category, book, shared, note, recurrence
            FROM {expenses} WHERE {scope} AND deleted_at IS NULL
            AND date BETWEEN @from AND @to
            ORDER BY date DESC, updated_at DESC, id
            """);
        command.Parameters.AddWithValue("from", from ?? new DateOnly(2000, 1, 1));
        command.Parameters.AddWithValue("to", to ?? new DateOnly(2100, 12, 31));
        await using var reader = await command.ExecuteReaderAsync(ct);
        var expenses = new List<Expense>();
        while (await reader.ReadAsync(ct))
            expenses.Add(new Expense(
                reader.GetGuid(0), reader.GetFieldValue<DateOnly>(1), reader.GetString(2),
                reader.GetInt64(3), reader.GetString(4), reader.GetString(5),
                reader.GetBoolean(6), reader.GetString(7), reader.GetString(8)));
        return expenses;
    }

    public async Task<List<CategoryLabel>> Categories(Guid? guestId, CancellationToken ct)
    {
        await using var command = ScopedCommand(guestId, "SELECT key,label,color,archived,icon FROM {categories} WHERE {scope} ORDER BY label,key");
        await using var reader = await command.ExecuteReaderAsync(ct);
        var labels = new List<CategoryLabel>();
        while (await reader.ReadAsync(ct))
            labels.Add(new(reader.GetString(0),reader.GetString(1),reader.GetString(2),reader.GetBoolean(3),
                reader.IsDBNull(4) ? null : reader.GetString(4)));
        return labels;
    }

    public async Task<CategoryLabel> SaveCategory(Guid? guestId, CategoryLabel category, CancellationToken ct)
    {
        await using var command = ScopedCommand(guestId, """
            INSERT INTO {categories}({ownerColumn}key,label,color,archived,icon)
            VALUES({ownerValue}@key,@label,@color,@archived,@icon)
            ON CONFLICT({ownerColumn}key) DO UPDATE SET label=excluded.label,color=excluded.color,
                archived=excluded.archived,icon=COALESCE(excluded.icon,{categories}.icon)
            RETURNING icon
            """);
        command.Parameters.AddWithValue("key",category.Key);
        command.Parameters.AddWithValue("label",category.Label);
        command.Parameters.AddWithValue("color",category.Color);
        command.Parameters.AddWithValue("archived",category.Archived);
        command.Parameters.AddWithValue("icon", NpgsqlTypes.NpgsqlDbType.Varchar,
            (object?)category.Icon ?? DBNull.Value);
        return category with { Icon = await command.ExecuteScalarAsync(ct) as string };
    }

    public async Task<bool> HasCategory(Guid? guestId, string key, CancellationToken ct)
    {
        if (!Expense.IsCustom(key)) return true;
        await using var command = ScopedCommand(guestId, "SELECT EXISTS(SELECT 1 FROM {categories} WHERE {scope} AND key=@key)");
        command.Parameters.AddWithValue("key",key);
        return await command.ExecuteScalarAsync(ct) is true;
    }

    private const string AddSql = """
        INSERT INTO {expenses} ({ownerColumn}id, date, title, amount_vnd, category, book, shared, note, recurrence)
        VALUES ({ownerValue}@id, @date, @title, @amount, @category, @book, @shared, @note, @recurrence)
        ON CONFLICT ({ownerColumn}id) DO NOTHING
        """;

    private const string ChangeSql = """
        UPDATE {expenses} SET date=@date, title=@title, amount_vnd=@amount,
            category=CASE WHEN @preserve_custom AND left(category,7)='custom_' THEN category ELSE @category END,
            book=@book, shared=@shared, note=@note, recurrence=@recurrence, updated_at=now()
        WHERE {scope} AND id=@id AND deleted_at IS NULL
        """;

    public async Task<bool> Save(Guid? guestId, Expense expense, bool adding, CancellationToken ct, bool preserveCustom = false)
    {
        await using var command = ScopedCommand(guestId, adding ? AddSql : ChangeSql);
        AddParameters(command, expense);
        if (!adding) command.Parameters.AddWithValue("preserve_custom", preserveCustom);
        if (await command.ExecuteNonQueryAsync(ct) > 0) return true;
        if (!adding) return false;

        // Recognize a retry without overwriting an edit or restoring a deleted row.
        await using var retry = ScopedCommand(guestId, """
            SELECT EXISTS (SELECT 1 FROM {expenses} WHERE {scope} AND id=@id AND deleted_at IS NULL
                AND date=@date AND title=@title AND amount_vnd=@amount AND category=@category
                AND book=@book AND shared=@shared AND note=@note AND recurrence=@recurrence)
            """);
        AddParameters(retry, expense);
        return await retry.ExecuteScalarAsync(ct) is true;
    }

    public async Task Remove(Guid? guestId, Guid id, CancellationToken ct)
    {
        await using var command = ScopedCommand(guestId,
            "UPDATE {expenses} SET deleted_at=now() WHERE {scope} AND id=@id AND deleted_at IS NULL");
        command.Parameters.AddWithValue("id", id);
        await command.ExecuteNonQueryAsync(ct);
    }

    public async Task<int> Import(IEnumerable<Expense> expenses, CancellationToken ct = default)
    {
        await using var connection = await db.OpenConnectionAsync(ct);
        await using var transaction = await connection.BeginTransactionAsync(ct);
        var count = 0;
        foreach (var expense in expenses)
        {
            await using var command = new NpgsqlCommand(WorkspaceSql(null, AddSql), connection, transaction);
            AddParameters(command, expense);
            count += await command.ExecuteNonQueryAsync(ct);
        }
        await transaction.CommitAsync(ct);
        return count;
    }

    private NpgsqlCommand ScopedCommand(Guid? guestId, string sql)
    {
        var command = db.CreateCommand(WorkspaceSql(guestId, sql));
        if (guestId is Guid id) command.Parameters.AddWithValue("guest", id);
        return command;
    }

    private static string WorkspaceSql(Guid? guestId, string sql)
    {
        // User input never supplies table names or predicates.
        var guest = guestId.HasValue;
        return sql.Replace("{expenses}", guest ? "aio_guest_expenses" : "expenses")
            .Replace("{categories}", guest ? "aio_guest_categories" : "tily_categories")
            .Replace("{scope}", guest ? "guest_id=@guest" : "TRUE")
            .Replace("{ownerColumn}", guest ? "guest_id," : "")
            .Replace("{ownerValue}", guest ? "@guest," : "");
    }

    private static void AddParameters(NpgsqlCommand command, Expense expense)
    {
        command.Parameters.AddWithValue("id", expense.Id);
        command.Parameters.AddWithValue("date", expense.Date);
        command.Parameters.AddWithValue("title", expense.Title);
        command.Parameters.AddWithValue("amount", expense.AmountVnd);
        command.Parameters.AddWithValue("category", expense.Category);
        command.Parameters.AddWithValue("book", expense.Book);
        command.Parameters.AddWithValue("shared", expense.Shared);
        command.Parameters.AddWithValue("note", expense.Note);
        command.Parameters.AddWithValue("recurrence", expense.Recurrence);
    }
}
