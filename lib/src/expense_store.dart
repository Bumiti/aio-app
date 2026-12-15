import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'expense.dart';

abstract interface class ExpenseStore {
  Future<List<Expense>> load();
  Future<void> save(Expense expense);
  Future<void> remove(Expense expense);
  Future<void> removeSamples();
}

Future<List<Expense>> loadSamples() async {
  final input = await rootBundle.loadString('assets/sample_expenses.json');
  final rows = (jsonDecode(input) as List).cast<Map<String, dynamic>>();
  return rows.map(Expense.fromRow).toList();
}

class SqliteExpenseStore implements ExpenseStore {
  SqliteExpenseStore({required this.seedSamples});

  final bool seedSamples;
  Future<Database>? _opening;

  Future<Database> _database() async {
    try {
      return await (_opening ??= _open());
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<Database> _open() async {
    final filename = path.join(await getDatabasesPath(), 'bumiti_expenses.db');
    final samples = seedSamples ? await loadSamples() : <Expense>[];
    return openDatabase(
      filename,
      version: 2,
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE expenses ADD COLUMN book TEXT NOT NULL DEFAULT 'bumiti'",
          );
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE expenses (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date TEXT NOT NULL,
            title TEXT NOT NULL,
            amount_vnd INTEGER NOT NULL CHECK (amount_vnd > 0),
            category TEXT NOT NULL,
            book TEXT NOT NULL DEFAULT 'bumiti',
            is_shared INTEGER NOT NULL CHECK (is_shared IN (0, 1)),
            note TEXT NOT NULL,
            is_sample INTEGER NOT NULL CHECK (is_sample IN (0, 1))
          )
        ''');
        final batch = db.batch();
        for (final sample in samples) {
          batch.insert('expenses', sample.toRow());
        }
        await batch.commit(noResult: true);
      },
    );
  }

  @override
  Future<List<Expense>> load() async {
    final rows = await (await _database()).query('expenses');
    return rows.map(Expense.fromRow).toList();
  }

  @override
  Future<void> save(Expense expense) async {
    final db = await _database();
    final id = expense.id;
    if (id == null) {
      await db.insert('expenses', expense.toRow());
    } else {
      await db.update(
        'expenses',
        expense.toRow(),
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  @override
  Future<void> remove(Expense expense) async {
    await (await _database()).delete(
      'expenses',
      where: 'id = ?',
      whereArgs: [expense.id!],
    );
  }

  @override
  Future<void> removeSamples() async {
    await (await _database()).delete('expenses', where: 'is_sample = 1');
  }
}

/// Session-only storage for browser previews and widget tests.
class PreviewExpenseStore implements ExpenseStore {
  PreviewExpenseStore({required this.seedSamples});

  final bool seedSamples;
  final _rows = <int, Map<String, Object?>>{};
  int _nextId = 1;
  Future<void>? _initializing;

  Future<void> _seed() async {
    if (!seedSamples) return;
    for (final sample in await loadSamples()) {
      final id = _nextId++;
      _rows[id] = {'id': id, ...sample.toRow()};
    }
  }

  @override
  Future<List<Expense>> load() async {
    await (_initializing ??= _seed());
    return _rows.values.map(Expense.fromRow).toList();
  }

  @override
  Future<void> save(Expense expense) async {
    final id = expense.id ?? _nextId++;
    _rows[id] = {'id': id, ...expense.toRow()};
  }

  @override
  Future<void> remove(Expense expense) async => _rows.remove(expense.id!);

  @override
  Future<void> removeSamples() async =>
      _rows.removeWhere((_, row) => row['is_sample'] == 1);
}
