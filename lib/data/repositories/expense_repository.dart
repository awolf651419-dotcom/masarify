import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/expense_filter.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for managing expenses and full backups.
abstract class ExpenseRepository {
  Future<List<ExpenseModel>> getExpenses({
    DateTime? start,
    DateTime? end,
    ExpenseFilter? filter,
    Map<int, CategoryModel>? categoriesById,
  });

  Future<ExpenseModel> insert(ExpenseModel expense);
  Future<void> update(ExpenseModel expense);
  Future<void> delete(int id);

  Future<({List<CategoryModel> categories, List<ExpenseModel> expenses})>
      getAllForBackup();

  Future<void> restoreFromBackup(
    List<CategoryModel> categories,
    List<ExpenseModel> expenses,
  );
}

/// Shared Arabic-normalized search matching across title, note, expression,
/// category name, and formatted amount.
bool matchesExpenseSearch(
  ExpenseModel expense,
  String rawQuery,
  Map<int, CategoryModel>? categoriesById,
) {
  final needle = ArabicNormalizer.normalize(rawQuery);
  if (needle.isEmpty) return true;

  final categoryName = categoriesById?[expense.categoryId]?.name ?? '';
  final fields = <String>[
    expense.title,
    expense.note ?? '',
    expense.calculationExpression ?? '',
    categoryName,
    CurrencyFormatter.formatNumber(expense.amount, respectPrivacy: false),
    expense.amount.toString(),
  ];

  return fields.any((field) => ArabicNormalizer.matches(field, needle));
}

/// SQLite implementation of [ExpenseRepository].
class SqliteExpenseRepository implements ExpenseRepository {
  SqliteExpenseRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<ExpenseModel>> getExpenses({
    DateTime? start,
    DateTime? end,
    ExpenseFilter? filter,
    Map<int, CategoryModel>? categoriesById,
  }) async {
    final db = await _appDatabase.database;
    final whereParts = <String>[];
    final args = <Object?>[];

    DateTime? effectiveStart = start;
    DateTime? effectiveEnd = end;

    if (filter != null && filter.hasCustomDateRange) {
      if (filter.customStartDate != null) {
        final s = filter.customStartDate!;
        effectiveStart = DateTime(s.year, s.month, s.day);
      } else {
        effectiveStart = null;
      }
      if (filter.customEndDate != null) {
        final e = filter.customEndDate!;
        // Inclusive end day converted to half-open exclusive next midnight.
        effectiveEnd = DateTime(e.year, e.month, e.day + 1);
      } else {
        effectiveEnd = null;
      }
    }

    if (effectiveStart != null) {
      whereParts.add('date >= ?');
      args.add(effectiveStart.millisecondsSinceEpoch);
    }
    if (effectiveEnd != null) {
      whereParts.add('date < ?');
      args.add(effectiveEnd.millisecondsSinceEpoch);
    }

    if (filter != null) {
      if (filter.categoryIds.isNotEmpty) {
        final placeholders =
            List<String>.filled(filter.categoryIds.length, '?').join(',');
        whereParts.add('category_id IN ($placeholders)');
        args.addAll(filter.categoryIds);
      }
      if (filter.minAmount != null) {
        whereParts.add('amount >= ?');
        args.add(filter.minAmount);
      }
      if (filter.maxAmount != null) {
        whereParts.add('amount <= ?');
        args.add(filter.maxAmount);
      }
    }

    final sort = filter?.sort ?? ExpenseSort.newest;
    final orderBy = switch (sort) {
      ExpenseSort.newest => 'date DESC, id DESC',
      ExpenseSort.oldest => 'date ASC, id ASC',
      ExpenseSort.highestAmount => 'amount DESC, date DESC',
      ExpenseSort.lowestAmount => 'amount ASC, date DESC',
    };

    final rows = await db.query(
      AppDatabase.expensesTable,
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: orderBy,
    );

    final results = rows.map(ExpenseModel.fromMap).toList();
    final query = filter?.searchQuery ?? '';
    if (query.trim().isEmpty) return results;

    return results
        .where((expense) => matchesExpenseSearch(expense, query, categoriesById))
        .toList();
  }

  @override
  Future<ExpenseModel> insert(ExpenseModel expense) async {
    final db = await _appDatabase.database;
    final id = await db.insert(
      AppDatabase.expensesTable,
      expense.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return expense.copyWith(id: id);
  }

  @override
  Future<void> update(ExpenseModel expense) async {
    if (expense.id == null) {
      throw ArgumentError('Cannot update an expense without an id.');
    }
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.expensesTable,
      expense.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[expense.id!],
    );
  }

  @override
  Future<void> delete(int id) async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.expensesTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<({List<CategoryModel> categories, List<ExpenseModel> expenses})>
      getAllForBackup() async {
    final db = await _appDatabase.database;
    final catRows = await db.query(
      AppDatabase.categoriesTable,
      orderBy: 'sort_order ASC, id ASC',
    );
    final expRows = await db.query(
      AppDatabase.expensesTable,
      orderBy: 'date ASC, id ASC',
    );
    return (
      categories: catRows.map(CategoryModel.fromMap).toList(),
      expenses: expRows.map(ExpenseModel.fromMap).toList(),
    );
  }

  @override
  Future<void> restoreFromBackup(
    List<CategoryModel> categories,
    List<ExpenseModel> expenses,
  ) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(AppDatabase.expensesTable);
      await txn.delete(AppDatabase.categoriesTable);

      for (final category in categories) {
        await txn.insert(
          AppDatabase.categoriesTable,
          category.toMap(includeId: category.id != null),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final expense in expenses) {
        await txn.insert(
          AppDatabase.expensesTable,
          expense.toMap(includeId: expense.id != null),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}

/// In-memory implementation of [ExpenseRepository] for widget tests.
class InMemoryExpenseRepository implements ExpenseRepository {
  InMemoryExpenseRepository({
    List<ExpenseModel>? initialExpenses,
    this.onRestoreCategories,
    this.categoriesProvider,
  }) {
    if (initialExpenses != null) {
      _items.addAll(initialExpenses);
      for (final e in _items) {
        if ((e.id ?? 0) >= _nextId) _nextId = (e.id ?? 0) + 1;
      }
    }
  }

  final List<ExpenseModel> _items = <ExpenseModel>[];
  int _nextId = 1;

  void Function(List<CategoryModel> categories)? onRestoreCategories;
  List<CategoryModel> Function()? categoriesProvider;

  int countForCategory(int categoryId) {
    return _items.where((e) => e.categoryId == categoryId).length;
  }

  void reassignCategory(int fromId, int toId) {
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].categoryId == fromId) {
        _items[i] = _items[i].copyWith(categoryId: toId);
      }
    }
  }

  @override
  Future<List<ExpenseModel>> getExpenses({
    DateTime? start,
    DateTime? end,
    ExpenseFilter? filter,
    Map<int, CategoryModel>? categoriesById,
  }) async {
    DateTime? effectiveStart = start;
    DateTime? effectiveEnd = end;

    if (filter != null && filter.hasCustomDateRange) {
      effectiveStart = filter.customStartDate != null
          ? DateTime(
              filter.customStartDate!.year,
              filter.customStartDate!.month,
              filter.customStartDate!.day,
            )
          : null;
      effectiveEnd = filter.customEndDate != null
          ? DateTime(
              filter.customEndDate!.year,
              filter.customEndDate!.month,
              filter.customEndDate!.day + 1,
            )
          : null;
    }

    var results = _items.where((expense) {
      if (effectiveStart != null && expense.date.isBefore(effectiveStart)) {
        return false;
      }
      if (effectiveEnd != null && !expense.date.isBefore(effectiveEnd)) {
        return false;
      }
      if (filter != null) {
        if (filter.categoryIds.isNotEmpty &&
            !filter.categoryIds.contains(expense.categoryId)) {
          return false;
        }
        if (filter.minAmount != null && expense.amount < filter.minAmount!) {
          return false;
        }
        if (filter.maxAmount != null && expense.amount > filter.maxAmount!) {
          return false;
        }
        if (filter.searchQuery.trim().isNotEmpty &&
            !matchesExpenseSearch(expense, filter.searchQuery, categoriesById)) {
          return false;
        }
      }
      return true;
    }).toList();

    final sort = filter?.sort ?? ExpenseSort.newest;
    results.sort((a, b) => switch (sort) {
          ExpenseSort.newest => b.date.compareTo(a.date) != 0
              ? b.date.compareTo(a.date)
              : (b.id ?? 0).compareTo(a.id ?? 0),
          ExpenseSort.oldest => a.date.compareTo(b.date) != 0
              ? a.date.compareTo(b.date)
              : (a.id ?? 0).compareTo(b.id ?? 0),
          ExpenseSort.highestAmount => b.amount.compareTo(a.amount) != 0
              ? b.amount.compareTo(a.amount)
              : b.date.compareTo(a.date),
          ExpenseSort.lowestAmount => a.amount.compareTo(b.amount) != 0
              ? a.amount.compareTo(b.amount)
              : b.date.compareTo(a.date),
        });

    return results;
  }

  @override
  Future<ExpenseModel> insert(ExpenseModel expense) async {
    final created = expense.copyWith(id: _nextId++);
    _items.add(created);
    return created;
  }

  @override
  Future<void> update(ExpenseModel expense) async {
    final index = _items.indexWhere((e) => e.id == expense.id);
    if (index != -1) {
      _items[index] = expense;
    }
  }

  @override
  Future<void> delete(int id) async {
    _items.removeWhere((e) => e.id == id);
  }

  @override
  Future<({List<CategoryModel> categories, List<ExpenseModel> expenses})>
      getAllForBackup() async {
    return (
      categories: categoriesProvider?.call() ?? <CategoryModel>[],
      expenses: List<ExpenseModel>.from(_items),
    );
  }

  @override
  Future<void> restoreFromBackup(
    List<CategoryModel> categories,
    List<ExpenseModel> expenses,
  ) async {
    onRestoreCategories?.call(categories);
    _items
      ..clear()
      ..addAll(expenses);
    _nextId = 1;
    for (final e in _items) {
      if ((e.id ?? 0) >= _nextId) _nextId = (e.id ?? 0) + 1;
    }
  }
}
