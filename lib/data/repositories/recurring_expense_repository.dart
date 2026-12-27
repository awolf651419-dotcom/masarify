import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for recurring expenses and fixed subscriptions.
abstract class RecurringExpenseRepository {
  Future<List<RecurringExpenseModel>> getAll();
  Future<RecurringExpenseModel> insert(RecurringExpenseModel item);
  Future<void> update(RecurringExpenseModel item);
  Future<void> delete(int id);
  Future<List<RecurringExpenseModel>> getAllForBackup();
  Future<void> restoreAll(List<RecurringExpenseModel> items);
}

/// SQLite implementation of [RecurringExpenseRepository].
class SqliteRecurringExpenseRepository implements RecurringExpenseRepository {
  SqliteRecurringExpenseRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<RecurringExpenseModel>> getAll() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.recurringExpensesTable,
      orderBy: 'is_active DESC, next_due_date ASC, id ASC',
    );
    return rows.map(RecurringExpenseModel.fromMap).toList();
  }

  @override
  Future<RecurringExpenseModel> insert(RecurringExpenseModel item) async {
    final db = await _appDatabase.database;
    final id = await db.insert(
      AppDatabase.recurringExpensesTable,
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return item.copyWith(id: id);
  }

  @override
  Future<void> update(RecurringExpenseModel item) async {
    if (item.id == null) {
      throw ArgumentError('Cannot update a recurring expense without an id.');
    }
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.recurringExpensesTable,
      item.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[item.id!],
    );
  }

  @override
  Future<void> delete(int id) async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.recurringExpensesTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<List<RecurringExpenseModel>> getAllForBackup() => getAll();

  @override
  Future<void> restoreAll(List<RecurringExpenseModel> items) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(AppDatabase.recurringExpensesTable);
      for (final item in items) {
        await txn.insert(
          AppDatabase.recurringExpensesTable,
          item.toMap(includeId: item.id != null),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}

/// In-memory implementation of [RecurringExpenseRepository] for tests.
class InMemoryRecurringExpenseRepository implements RecurringExpenseRepository {
  InMemoryRecurringExpenseRepository({
    List<RecurringExpenseModel>? initialItems,
  }) {
    if (initialItems != null) {
      _items.addAll(initialItems);
      for (final item in _items) {
        if ((item.id ?? 0) >= _nextId) _nextId = (item.id ?? 0) + 1;
      }
    }
  }

  final List<RecurringExpenseModel> _items = <RecurringExpenseModel>[];
  int _nextId = 1;

  @override
  Future<List<RecurringExpenseModel>> getAll() async {
    final sorted = List<RecurringExpenseModel>.from(_items)
      ..sort((a, b) {
        final activeCmp = (b.isActive ? 1 : 0).compareTo(a.isActive ? 1 : 0);
        if (activeCmp != 0) return activeCmp;
        final dateCmp = a.nextDueDate.compareTo(b.nextDueDate);
        if (dateCmp != 0) return dateCmp;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });
    return sorted;
  }

  @override
  Future<RecurringExpenseModel> insert(RecurringExpenseModel item) async {
    final created = item.copyWith(id: _nextId++);
    _items.add(created);
    return created;
  }

  @override
  Future<void> update(RecurringExpenseModel item) async {
    final idx = _items.indexWhere((i) => i.id == item.id);
    if (idx != -1) {
      _items[idx] = item;
    }
  }

  @override
  Future<void> delete(int id) async {
    _items.removeWhere((i) => i.id == id);
  }

  @override
  Future<List<RecurringExpenseModel>> getAllForBackup() => getAll();

  @override
  Future<void> restoreAll(List<RecurringExpenseModel> items) async {
    _items
      ..clear()
      ..addAll(items);
    _nextId = 1;
    for (final item in _items) {
      if ((item.id ?? 0) >= _nextId) _nextId = (item.id ?? 0) + 1;
    }
  }
}
