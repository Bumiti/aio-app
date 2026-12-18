using System.ComponentModel.DataAnnotations;

internal record CategoryChange(string? Label, string? Color, bool Archived, string? Icon = null);
internal record CategoryLabel(string Key, string Label, string Color, bool Archived, string? Icon = null)
{
    private static readonly HashSet<string> Icons =
    [
        "label", "food", "coffee", "travel", "home", "health", "shopping",
        "gift", "leisure", "education", "bills", "pets"
    ];

    public static bool ValidIcon(string? value) => value is null || Icons.Contains(value);
}

internal record Expense(
    Guid Id, DateOnly Date, string Title, long AmountVnd, string Category,
    string Book, bool Shared, string Note, string Recurrence = "none")
{
    private static readonly HashSet<string> Categories =
    [
        "food", "coffee", "transport", "home", "leisure", "other", "health",
        "groceries", "gifts", "shopping"
    ];

    public static bool IsCustom(string? value) =>
        value is { Length: 43 } && value.StartsWith("custom_", StringComparison.Ordinal)
        && Guid.TryParseExact(value[7..], "D", out var id) && id != Guid.Empty;

    public static bool ValidCategory(string? value) =>
        value is not null && (Categories.Contains(value) || IsCustom(value));

    public Expense Clean()
    {
        if (Recurrence is not ("none" or "daily" or "weekly" or "monthly") || Id == Guid.Empty || Date.Year is < 2000 or > 2100 ||
            string.IsNullOrWhiteSpace(Title) || Title.Trim().Length > 120 ||
            AmountVnd is < 1 or > 9_999_999_999 ||
            !ValidCategory(Category) || Book is not ("bumiti" or "baby") ||
            (Note?.Trim().Length ?? 0) > 500)
            throw new ValidationException("Invalid date, title, amount, category, book or expense ID.");

        return this with { Title = Title.Trim(), Note = Note?.Trim() ?? "" };
    }
}
