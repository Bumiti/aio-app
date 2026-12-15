using System.ComponentModel.DataAnnotations;

internal record Expense(
    Guid Id, DateOnly Date, string Title, long AmountVnd, string Category,
    string Book, bool Shared, string Note)
{
    private static readonly HashSet<string> Categories =
    [
        "food", "coffee", "transport", "home", "leisure", "other", "health",
        "groceries", "gifts", "shopping"
    ];

    public Expense Clean()
    {
        if (Id == Guid.Empty || Date.Year is < 2000 or > 2100 ||
            string.IsNullOrWhiteSpace(Title) || Title.Trim().Length > 120 ||
            AmountVnd is < 1 or > 9_999_999_999 ||
            !Categories.Contains(Category) || Book is not ("bumiti" or "baby") ||
            (Note?.Trim().Length ?? 0) > 500)
            throw new ValidationException("Invalid date, title, amount, category, book or expense ID.");

        return this with { Title = Title.Trim(), Note = Note?.Trim() ?? "" };
    }
}
