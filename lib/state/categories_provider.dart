import 'package:flutter/foundation.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/repositories/category_repository.dart';

/// Manages active and archived expense categories.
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

  /// Returns the default fallback category ("أخرى") if present.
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
  }) async {
    final created = await _repository.insert(
      CategoryModel(
        name: name.trim(),
        iconKey: iconKey,
        colorValue: colorValue,
        isDefault: false,
        isArchived: false,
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
