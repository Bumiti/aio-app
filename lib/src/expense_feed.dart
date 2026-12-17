import 'package:flutter/foundation.dart';

import 'expense.dart';
import 'expense_ledger.dart';
import 'expense_store.dart';
import 'tily_account.dart';

/// One in-memory view per authenticated store. The owner disposes it on sign-out.
class ExpenseFeed extends ChangeNotifier {
  ExpenseFeed(this._store, this._session);
  final ExpenseStore _store;
  final TiLySession? _session;
  final _age = Stopwatch();
  int _generation = 0;
  int _catalogRevision = 0;
  Future<void>? _pending;
  List<Expense>? _entries;
  List<ExpenseCategory> _categories = ExpenseCategory.values;
  ExpenseLedger? _ledger;
  bool _failed = false;
  bool _disposed = false;

  List<Expense>? get entries => _entries;
  List<ExpenseCategory> get categories => _categories;
  bool get failed => _failed;
  ExpenseLedger get ledger =>
      _ledger ??= ExpenseLedger(_entries ?? const [], _categories);

  bool belongsTo(ExpenseStore store, TiLySession? session) =>
      !_disposed &&
      identical(store, _store) &&
      _session?.user.id == session?.user.id &&
      _session?.user.role == session?.user.role &&
      identical(_session?.client, session?.client);

  Future<void> ensureLoaded() {
    if (!_failed &&
        _entries != null &&
        _age.elapsed < const Duration(seconds: 30)) {
      return _pending ?? Future.value();
    }
    return refresh();
  }

  /// A write must supersede a read that started before that write completed.
  Future<void> refresh({bool afterWrite = false}) {
    if (_disposed) return Future.value();
    if (!afterWrite && _pending != null) return _pending!;
    final generation = ++_generation;
    return _pending = _load(generation).whenComplete(() {
      if (generation == _generation) _pending = null;
    });
  }

  Future<void> _load(int generation) async {
    final catalog = _loadCategories(generation, _catalogRevision);
    try {
      final rows = await _store.load();
      if (generation != _generation) return;
      _entries = List.unmodifiable(expensesByDate(rows));
      _ledger = null;
      _failed = false;
      _age
        ..reset()
        ..start();
    } catch (_) {
      if (generation != _generation) return;
      _failed = true;
    }
    notifyListeners();
    await catalog;
  }

  Future<void> _loadCategories(int generation, int revision) async {
    final session = _session;
    if (session == null) return;
    try {
      final changes = await session.client.categories();
      if (generation != _generation || revision != _catalogRevision) return;
      _categories = ExpenseCategory.merge(changes);
      _ledger = null;
      notifyListeners();
    } catch (_) {
      // Keep the last good catalogue when the optional request fails.
    }
  }

  void setCategories(List<ExpenseCategory> items) {
    if (_disposed) return;
    _catalogRevision++;
    _categories = List.unmodifiable(items);
    _ledger = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _entries = null;
    _categories = ExpenseCategory.values;
    _ledger = null;
    super.dispose();
  }
}
