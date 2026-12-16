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
            CREATE INDEX IF NOT EXISTS expenses_active_date
                ON expenses (date DESC, updated_at DESC, id) WHERE deleted_at IS NULL;
            """, connection, transaction);
        await command.ExecuteNonQueryAsync(ct);
        await transaction.CommitAsync(ct);
    }

    public async Task<List<Expense>> List(DateOnly? from, DateOnly? to, CancellationToken ct)
    {
        await using var command = db.CreateCommand("""
            SELECT id, date, title, amount_vnd, category, book, shared, note
            FROM expenses WHERE deleted_at IS NULL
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
                reader.GetBoolean(6), reader.GetString(7)));
        return expenses;
    }

    public async Task<List<CategoryLabel>> Categories(CancellationToken ct)
    {
        await using var command = db.CreateCommand("SELECT key,label,color,archived FROM tily_categories ORDER BY label,key");
        await using var reader = await command.ExecuteReaderAsync(ct);
        var labels = new List<CategoryLabel>();
        while (await reader.ReadAsync(ct))
            labels.Add(new(reader.GetString(0),reader.GetString(1),reader.GetString(2),reader.GetBoolean(3)));
        return labels;
    }

    public async Task SaveCategory(CategoryLabel category, CancellationToken ct)
    {
        await using var command = db.CreateCommand("""
            INSERT INTO tily_categories(key,label,color,archived) VALUES(@key,@label,@color,@archived)
            ON CONFLICT(key) DO UPDATE SET label=excluded.label,color=excluded.color,archived=excluded.archived
            """);
        command.Parameters.AddWithValue("key",category.Key);
        command.Parameters.AddWithValue("label",category.Label);
        command.Parameters.AddWithValue("color",category.Color);
        command.Parameters.AddWithValue("archived",category.Archived);
        await command.ExecuteNonQueryAsync(ct);
    }

    public async Task<bool> HasCategory(string key, CancellationToken ct)
    {
        if (!Expense.IsCustom(key)) return true;
        await using var command = db.CreateCommand("SELECT EXISTS(SELECT 1 FROM tily_categories WHERE key=@key)");
        command.Parameters.AddWithValue("key",key);
        return await command.ExecuteScalarAsync(ct) is true;
    }

    private const string AddSql = """
        INSERT INTO expenses (id, date, title, amount_vnd, category, book, shared, note)
        VALUES (@id, @date, @title, @amount, @category, @book, @shared, @note)
        ON CONFLICT (id) DO NOTHING
        """;

    private const string ChangeSql = """
        UPDATE expenses SET date=@date, title=@title, amount_vnd=@amount,
            category=CASE WHEN @preserve_custom AND left(category,7)='custom_' THEN category ELSE @category END,
            book=@book, shared=@shared, note=@note, updated_at=now()
        WHERE id=@id AND deleted_at IS NULL
        """;

    public async Task<bool> Save(Expense expense, bool adding, CancellationToken ct, bool preserveCustom = false)
    {
        await using var command = db.CreateCommand(adding ? AddSql : ChangeSql);
        AddParameters(command, expense);
        if (!adding) command.Parameters.AddWithValue("preserve_custom", preserveCustom);
        if (await command.ExecuteNonQueryAsync(ct) > 0) return true;
        if (!adding) return false;

        // Recognize a retry without overwriting an edit or restoring a deleted row.
        await using var retry = db.CreateCommand("""
            SELECT EXISTS (SELECT 1 FROM expenses WHERE id=@id AND deleted_at IS NULL
                AND date=@date AND title=@title AND amount_vnd=@amount AND category=@category
                AND book=@book AND shared=@shared AND note=@note)
            """);
        AddParameters(retry, expense);
        return await retry.ExecuteScalarAsync(ct) is true;
    }

    public async Task Remove(Guid id, CancellationToken ct)
    {
        await using var command = db.CreateCommand(
            "UPDATE expenses SET deleted_at=now() WHERE id=@id AND deleted_at IS NULL");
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
            await using var command = new NpgsqlCommand(AddSql, connection, transaction);
            AddParameters(command, expense);
            count += await command.ExecuteNonQueryAsync(ct);
        }
        await transaction.CommitAsync(ct);
        return count;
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
    }
}
