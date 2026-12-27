import 'package:masarify/core/constants/category_presets.dart';
import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for managing expense categories and display order.
abstract class CategoryRepository {
  Future<List<CategoryModel>> getAll({bool includeArchived = false});
  Future<CategoryModel> insert(CategoryModel category);
  Future<void> update(CategoryModel category);
  Future<void> reorder(List<int> orderedIds);
  Future<void> archive(int id, {required bool archived});
  Future<int> countExpenses(int categoryId);
  Future<void> delete(int id, {int? reassignToCategoryId});
}

/// SQLite implementation of [CategoryRepository].
class SqliteCategoryRepository implements CategoryRepository {
  SqliteCategoryRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<CategoryModel>> getAll({bool includeArchived = false}) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.categoriesTable,
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(CategoryModel.fromMap).toList();
  }

  @override
  Future<CategoryModel> insert(CategoryModel category) async {
    final db = await _appDatabase.database;
    final maxRows = await db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS max_order FROM ${AppDatabase.categoriesTable}',
    );
    final nextOrder = category.sortOrder > 0
        ? category.sortOrder
        : ((maxRows.first['max_order'] as int? ?? -1) + 1);
    final toInsert = category.copyWith(sortOrder: nextOrder);
    final id = await db.insert(
      AppDatabase.categoriesTable,
      toInsert.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return toInsert.copyWith(id: id);
  }

  @override
  Future<void> update(CategoryModel category) async {
    if (category.id == null) {
      throw ArgumentError('Cannot update a category without an id.');
    }
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.categoriesTable,
      category.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[category.id!],
    );
  }

  @override
  Future<void> reorder(List<int> orderedIds) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update(
          AppDatabase.categoriesTable,
          <String, Object?>{'sort_order': i},
          where: 'id = ?',
          whereArgs: <Object>[orderedIds[i]],
        );
      }
    });
  }

  @override
  Future<void> archive(int id, {required bool archived}) async {
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.categoriesTable,
      <String, Object?>{'is_archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<int> countExpenses(int categoryId) async {
    final db = await _appDatabase.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM ${AppDatabase.expensesTable} WHERE category_id = ?',
      <Object>[categoryId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<void> delete(int id, {int? reassignToCategoryId}) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      if (reassignToCategoryId != null && reassignToCategoryId != id) {
        await txn.update(
          AppDatabase.expensesTable,
          <String, Object?>{'category_id': reassignToCategoryId},
          where: 'category_id = ?',
          whereArgs: <Object>[id],
        );
        await txn.update(
          AppDatabase.recurringExpensesTable,
          <String, Object?>{'category_id': reassignToCategoryId},
          where: 'category_id = ?',
          whereArgs: <Object>[id],
        );
      }
      await txn.delete(
        AppDatabase.categoriesTable,
        where: 'id = ?',
        whereArgs: <Object>[id],
      );
    });
  }
}

/// In-memory implementation of [CategoryRepository] for widget tests.
class InMemoryCategoryRepository implements CategoryRepository {
  InMemoryCategoryRepository({
    List<CategoryModel>? initialCategories,
    this.onReassignExpenses,
    this.expenseCounter,
  }) {
    final seeds = initialCategories ??
        <CategoryModel>[
          for (var i = 0; i < CategoryPresets.defaultCategories.length; i++)
            CategoryModel(
              id: i + 1,
              name: CategoryPresets.defaultCategories[i].name,
              iconKey: CategoryPresets.defaultCategories[i].iconKey,
              colorValue: CategoryPresets.defaultCategories[i].colorValue,
              isDefault: true,
              sortOrder: i,
            ),
        ];
    _items.addAll(seeds);
    for (final c in _items) {
      if ((c.id ?? 0) >= _nextId) _nextId = (c.id ?? 0) + 1;
    }
  }

  final List<CategoryModel> _items = <CategoryModel>[];
  int _nextId = 1;

  void Function(int fromId, int toId)? onReassignExpenses;
  int Function(int categoryId)? expenseCounter;

  List<CategoryModel> get currentItems => List<CategoryModel>.unmodifiable(_items);

  @override
  Future<List<CategoryModel>> getAll({bool includeArchived = false}) async {
    final filtered = includeArchived
        ? List<CategoryModel>.from(_items)
        : _items.where((c) => !c.isArchived).toList();
    filtered.sort((a, b) {
      final orderCmp = a.sortOrder.compareTo(b.sortOrder);
      if (orderCmp != 0) return orderCmp;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return filtered;
  }

  @override
  Future<CategoryModel> insert(CategoryModel category) async {
    final maxOrder = _items.isEmpty
        ? -1
        : _items.map((c) => c.sortOrder).reduce((a, b) => a > b ? a : b);
    final created = category.copyWith(
      id: _nextId++,
      sortOrder: category.sortOrder > 0 ? category.sortOrder : maxOrder + 1,
    );
    _items.add(created);
    return created;
  }

  @override
  Future<void> update(CategoryModel category) async {
    final index = _items.indexWhere((c) => c.id == category.id);
    if (index != -1) {
      _items[index] = category;
    }
  }

  @override
  Future<void> reorder(List<int> orderedIds) async {
    for (var i = 0; i < orderedIds.length; i++) {
      final idx = _items.indexWhere((c) => c.id == orderedIds[i]);
      if (idx != -1) {
        _items[idx] = _items[idx].copyWith(sortOrder: i);
      }
    }
  }

  @override
  Future<void> archive(int id, {required bool archived}) async {
    final index = _items.indexWhere((c) => c.id == id);
    if (index != -1) {
      _items[index] = _items[index].copyWith(isArchived: archived);
    }
  }

  @override
  Future<int> countExpenses(int categoryId) async {
    return expenseCounter?.call(categoryId) ?? 0;
  }

  @override
  Future<void> delete(int id, {int? reassignToCategoryId}) async {
    if (reassignToCategoryId != null && reassignToCategoryId != id) {
      onReassignExpenses?.call(id, reassignToCategoryId);
    }
    _items.removeWhere((c) => c.id == id);
  }

  void replaceAll(List<CategoryModel> categories) {
    _items
      ..clear()
      ..addAll(categories);
    _nextId = 1;
    for (final c in _items) {
      if ((c.id ?? 0) >= _nextId) _nextId = (c.id ?? 0) + 1;
    }
  }
}
