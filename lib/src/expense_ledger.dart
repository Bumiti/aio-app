import 'expense.dart';
import 'search_text.dart';

enum ExpenseScope { all, shared, personal }

/// A sheet owns its working selection. Only an explicit Apply returns one.
class ExpenseFilter {
  const ExpenseFilter.empty() : query = '', categories = const {};
  ExpenseFilter({
    required String query,
    required Set<ExpenseCategory> categories,
  }) : query = query.trim(),
       categories = Set.unmodifiable(categories);

  final String query;
  final Set<ExpenseCategory> categories;
  bool get active => query.isNotEmpty || categories.isNotEmpty;
  int get count => categories.length + (query.isEmpty ? 0 : 1);
}

class _Row {
  _Row(this.expense, String label)
    : search = searchText('${expense.title} ${expense.note} $label');
  final Expense expense;
  final String search;
}

/// Owned by the current ledger screen. Never shared across sessions.
/// Index labels once per load, including renamed and historical categories.
class ExpenseLedger {
  ExpenseLedger(Iterable<Expense> sorted, List<ExpenseCategory> catalog) {
    for (final item in catalog) {
      _labels[item.name] = item;
    }
    for (final e in sorted) {
      final category = _labels.putIfAbsent(e.category.name, () => e.category);
      (_months[(e.date.year, e.date.month)] ??= []).add(
        _Row(e, category.label),
      );
    }
  }
  final _months = <(int, int), List<_Row>>{};
  final _labels = <String, ExpenseCategory>{};
  Iterable<ExpenseCategory> get categories => _labels.values;
  ExpenseCategory labelFor(ExpenseCategory category) =>
      _labels[category.name] ?? category;

  /// Use the same predicate for the list, day markers and totals.
  ExpenseResults select(
    DateTime month, {
    ExpenseBook? book,
    ExpenseScope scope = ExpenseScope.all,
    ExpenseFilter filter = const ExpenseFilter.empty(),
  }) {
    final result = ExpenseResults._();
    final terms = searchText(filter.query)
        .split(' ')
        .where((word) => word.isNotEmpty)
        .toList();
    for (final row in _months[(month.year, month.month)] ?? const <_Row>[]) {
      final e = row.expense;
      if (book != null && e.book != book) continue;
      if (scope == ExpenseScope.shared && !e.shared ||
          scope == ExpenseScope.personal && e.shared) {
        continue;
      }
      if (!terms.every(row.search.contains)) continue;
      // Category counts describe all search matches before narrowing by
      // category, so the user can keep adding alternatives to the draft.
      final previous = result.facets[e.category] ?? (count: 0, amount: 0);
      result.facets[e.category] = (
        count: previous.count + 1,
        amount: previous.amount + e.amountVnd,
      );
      result.subtotal += e.amountVnd;
      if (filter.categories.isNotEmpty &&
          !filter.categories.contains(e.category)) {
        continue;
      }
      result._add(e);
    }
    return result;
  }
}

class ExpenseResults {
  ExpenseResults._();
  final facets = <ExpenseCategory, ({int count, int amount})>{};
  int subtotal = 0;
  final byDay = <DateTime, List<Expense>>{};
  final totals = <DateTime, int>{};
  int count = 0;
  int total = 0;
  int shared = 0;

  void _add(Expense e) {
    final d = DateTime(e.date.year, e.date.month, e.date.day);
    (byDay[d] ??= []).add(e);
    totals[d] = (totals[d] ?? 0) + e.amountVnd;
    total += e.amountVnd;
    count++;
    if (e.shared) shared += e.amountVnd;
  }
}
