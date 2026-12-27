import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for salaries, allowances, bonuses, incentives, and advances.
abstract class IncomeRepository {
  Future<List<IncomeModel>> getIncomes({DateTime? start, DateTime? end});
  Future<IncomeModel> insert(IncomeModel income);
  Future<void> update(IncomeModel income);
  Future<void> delete(int id);
  Future<List<IncomeModel>> getAllForBackup();
  Future<void> restoreAll(List<IncomeModel> incomes);
}

/// SQLite implementation of [IncomeRepository].
class SqliteIncomeRepository implements IncomeRepository {
  SqliteIncomeRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<IncomeModel>> getIncomes({DateTime? start, DateTime? end}) async {
    final db = await _appDatabase.database;
    final whereParts = <String>[];
    final args = <Object?>[];

    if (start != null) {
      whereParts.add('date >= ?');
      args.add(start.millisecondsSinceEpoch);
    }
    if (end != null) {
      whereParts.add('date < ?');
      args.add(end.millisecondsSinceEpoch);
    }

    final rows = await db.query(
      AppDatabase.incomesTable,
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(IncomeModel.fromMap).toList();
  }

  @override
  Future<IncomeModel> insert(IncomeModel income) async {
    final db = await _appDatabase.database;
    final id = await db.insert(
      AppDatabase.incomesTable,
      income.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return income.copyWith(id: id);
  }

  @override
  Future<void> update(IncomeModel income) async {
    if (income.id == null) {
      throw ArgumentError('Cannot update an income without an id.');
    }
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.incomesTable,
      income.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[income.id!],
    );
  }

  @override
  Future<void> delete(int id) async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.incomesTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<List<IncomeModel>> getAllForBackup() async {
    return getIncomes();
  }

  @override
  Future<void> restoreAll(List<IncomeModel> incomes) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(AppDatabase.incomesTable);
      for (final income in incomes) {
        await txn.insert(
          AppDatabase.incomesTable,
          income.toMap(includeId: income.id != null),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}

/// In-memory implementation of [IncomeRepository] for tests.
class InMemoryIncomeRepository implements IncomeRepository {
  final List<IncomeModel> _items = <IncomeModel>[];
  int _nextId = 1;

  @override
  Future<List<IncomeModel>> getIncomes({DateTime? start, DateTime? end}) async {
    final results = _items.where((item) {
      if (start != null && item.date.isBefore(start)) return false;
      if (end != null && !item.date.isBefore(end)) return false;
      return true;
    }).toList();
    results.sort((a, b) => b.date.compareTo(a.date));
    return results;
  }

  @override
  Future<IncomeModel> insert(IncomeModel income) async {
    final created = income.copyWith(id: _nextId++);
    _items.add(created);
    return created;
  }

  @override
  Future<void> update(IncomeModel income) async {
    final idx = _items.indexWhere((i) => i.id == income.id);
    if (idx != -1) _items[idx] = income;
  }

  @override
  Future<void> delete(int id) async {
    _items.removeWhere((i) => i.id == id);
  }

  @override
  Future<List<IncomeModel>> getAllForBackup() async =>
      List<IncomeModel>.from(_items);

  @override
  Future<void> restoreAll(List<IncomeModel> incomes) async {
    _items
      ..clear()
      ..addAll(incomes);
    _nextId = 1;
    for (final i in _items) {
      if ((i.id ?? 0) >= _nextId) _nextId = (i.id ?? 0) + 1;
    }
  }
}
