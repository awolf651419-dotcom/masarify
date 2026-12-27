import 'package:flutter/foundation.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/repositories/category_repository.dart';

/// Manages active and archived expense categories, counts, and display order.
class CategoriesProvider extends ChangeNotifier {
  CategoriesProvider(this._repository);

  final CategoryRepository _repository;

  List<CategoryModel> _allCategories = <CategoryModel>[];
  Map<int, CategoryModel> _byId = <int, CategoryModel>{};
  Map<int, int> _expenseCounts = <int, int>{};
  bool _isLoading = false;

  bool get isLoading => _isLoading;

  List<CategoryModel> get allCategories => List.unmodifiable(_allCategories);

  List<CategoryModel> get activeCategories =>
      _allCategories.where((c) => !c.isArchived).toList(growable: false);

  List<CategoryModel> get archivedCategories =>
      _allCategories.where((c) => c.isArchived).toList(growable: false);

  Map<int, CategoryModel> get byId => Map.unmodifiable(_byId);

  CategoryModel? categoryById(int id) => _byId[id];

  int expenseCountFor(int id) => _expenseCounts[id] ?? 0;

  CategoryModel? get fallbackOtherCategory {
    final active = activeCategories;
    for (final c in active) {
      if (c.iconKey == 'other' || c.name == 'أخرى') return c;
    }
    return active.isNotEmpty ? active.first : null;
  }

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _reloadInternal();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshCounts() async {
    final counts = <int, int>{};
    for (final cat in _allCategories) {
      final id = cat.id;
      if (id != null) {
        counts[id] = await _repository.countExpenses(id);
      }
    }
    _expenseCounts = counts;
    notifyListeners();
  }

  Future<void> _reloadInternal() async {
    _allCategories = await _repository.getAll(includeArchived: true);
    _byId = <int, CategoryModel>{
      for (final c in _allCategories)
        if (c.id != null) c.id!: c,
    };
    final counts = <int, int>{};
    for (final c in _allCategories) {
      final id = c.id;
      if (id != null) {
        counts[id] = await _repository.countExpenses(id);
      }
    }
    _expenseCounts = counts;
  }

  Future<CategoryModel> addCategory({
    required String name,
    required String iconKey,
    required int colorValue,
    double monthlyBudget = 0.0,
  }) async {
    final created = await _repository.insert(
      CategoryModel(
        name: name.trim(),
        iconKey: iconKey,
        colorValue: colorValue,
        isDefault: false,
        isArchived: false,
        monthlyBudget: monthlyBudget < 0 ? 0.0 : monthlyBudget,
      ),
    );
    await _reloadInternal();
    notifyListeners();
    return created;
  }

  Future<void> updateCategory(CategoryModel category) async {
    await _repository.update(category);
    await _reloadInternal();
    notifyListeners();
  }

  /// Drag-and-drop reorder of active categories persisted atomically to SQLite.
  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    final active = activeCategories.toList();
    if (oldIndex < 0 || oldIndex >= active.length) return;
    if (newIndex < 0 || newIndex >= active.length || oldIndex == newIndex) {
      return;
    }

    final moved = active.removeAt(oldIndex);
    active.insert(newIndex, moved);
    await _persistActiveOrder(active);
  }

  /// Moves category [id] one position up or down inside the active list.
  Future<void> moveCategory(int id, {required bool moveUp}) async {
    final active = activeCategories.toList();
    final idx = active.indexWhere((c) => c.id == id);
    if (idx == -1) return;
    final target = moveUp ? idx - 1 : idx + 1;
    if (target < 0 || target >= active.length) return;
    final item = active.removeAt(idx);
    active.insert(target, item);
    await _persistActiveOrder(active);
  }

  Future<void> _persistActiveOrder(List<CategoryModel> orderedActive) async {
    final orderedIds = orderedActive
        .map((c) => c.id)
        .whereType<int>()
        .toList(growable: false);

    // Optimistic local update for snappy drag animation.
    final archived = archivedCategories;
    _allCategories = <CategoryModel>[
      for (var i = 0; i < orderedActive.length; i++)
        orderedActive[i].copyWith(sortOrder: i),
      ...archived,
    ];
    _byId = <int, CategoryModel>{
      for (final c in _allCategories)
        if (c.id != null) c.id!: c,
    };
    notifyListeners();

    await _repository.reorder(orderedIds);
    await _reloadInternal();
    notifyListeners();
  }

  Future<void> archiveCategory(int id, {required bool archived}) async {
    await _repository.archive(id, archived: archived);
    await _reloadInternal();
    notifyListeners();
  }

  Future<void> deleteCategory(int id, {int? reassignToCategoryId}) async {
    await _repository.delete(id, reassignToCategoryId: reassignToCategoryId);
    await _reloadInternal();
    notifyListeners();
  }
}
