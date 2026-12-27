import 'package:flutter/foundation.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';
import 'package:masarify/data/repositories/recurring_expense_repository.dart';
import 'package:masarify/state/expenses_provider.dart';

/// Manages recurring expense rules, monthly estimates, automatic catch-up
/// logging, manual due confirmations, and backup/restore helpers.
class RecurringProvider extends ChangeNotifier {
  RecurringProvider(
    this._repository, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final RecurringExpenseRepository _repository;
  final DateTime Function() _clock;

  List<RecurringExpenseModel> _items = <RecurringExpenseModel>[];
  bool _isLoading = false;
  bool _isLoaded = false;
  bool _processingDue = false;

  List<RecurringExpenseModel> get items => List.unmodifiable(_items);
  List<RecurringExpenseModel> get activeItems =>
      _items.where((i) => i.isActive).toList(growable: false);
  bool get isLoading => _isLoading;
  bool get isLoaded => _isLoaded;

  double get totalMonthlyEstimate => activeItems.fold<double>(
        0.0,
        (sum, item) => sum + item.monthlyEquivalent,
      );

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  List<RecurringExpenseModel> get dueItems {
    final today = _dayOnly(_clock());
    return activeItems
        .where((item) => !_dayOnly(item.nextDueDate).isAfter(today))
        .toList(growable: false);
  }

  List<RecurringExpenseModel> get pendingManualDueItems =>
      dueItems.where((item) => !item.autoLog).toList(growable: false);

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();
    try {
      _items = await _repository.getAll();
      _isLoaded = true;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<RecurringExpenseModel> addRule({
    required String title,
    required double amount,
    required int categoryId,
    RecurrenceFrequency frequency = RecurrenceFrequency.monthly,
    int dayOfMonth = 1,
    String? note,
    bool autoLog = true,
    required DateTime nextDueDate,
  }) async {
    final cleanDue = _dayOnly(nextDueDate);
    final created = await _repository.insert(
      RecurringExpenseModel(
        title: title.trim(),
        amount: amount < 0 ? 0.0 : amount,
        categoryId: categoryId,
        frequency: frequency,
        dayOfMonth: dayOfMonth.clamp(1, 31),
        note: (note != null && note.trim().isNotEmpty) ? note.trim() : null,
        autoLog: autoLog,
        isActive: true,
        nextDueDate: cleanDue,
        createdAt: _clock(),
      ),
    );
    _items = await _repository.getAll();
    notifyListeners();
    return created;
  }

  Future<void> updateRule(RecurringExpenseModel item) async {
    await _repository.update(item);
    _items = await _repository.getAll();
    notifyListeners();
  }

  Future<void> toggleActive(int id, bool active) async {
    final idx = _items.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    await _repository.update(_items[idx].copyWith(isActive: active));
    _items = await _repository.getAll();
    notifyListeners();
  }

  Future<void> deleteRule(int id) async {
    await _repository.delete(id);
    _items = await _repository.getAll();
    notifyListeners();
  }

  /// Automatically logs up to 12 overdue occurrences per active `autoLog` rule,
  /// persisting each updated `nextDueDate` immediately to avoid duplicates.
  Future<int> processDueAutoItems(ExpensesProvider expensesProvider) async {
    if (_processingDue || !_isLoaded) return 0;
    _processingDue = true;
    var loggedCount = 0;
    try {
      final today = _dayOnly(_clock());
      final snapshot = List<RecurringExpenseModel>.from(_items);
      for (final rule in snapshot) {
        if (!rule.isActive || !rule.autoLog || rule.id == null) continue;
        var current = rule;
        var iterations = 0;
        while (!_dayOnly(current.nextDueDate).isAfter(today) &&
            iterations < 12) {
          final dueDate = _dayOnly(current.nextDueDate);
          await expensesProvider.addExpense(
            amount: current.amount,
            categoryId: current.categoryId,
            title: current.title,
            note: current.note ?? 'مصروف متكرر (${current.frequency.labelAr})',
            date: dueDate,
          );
          final nextDate = current.advanceDate(dueDate);
          current = current.copyWith(
            nextDueDate: nextDate,
            lastLoggedDate: dueDate,
          );
          await _repository.update(current);
          loggedCount++;
          iterations++;
        }
      }
      if (loggedCount > 0) {
        _items = await _repository.getAll();
        notifyListeners();
      }
    } finally {
      _processingDue = false;
    }
    return loggedCount;
  }

  Future<void> confirmManualDue(
    RecurringExpenseModel item,
    ExpensesProvider expensesProvider,
  ) async {
    final dueDate = _dayOnly(item.nextDueDate);
    await expensesProvider.addExpense(
      amount: item.amount,
      categoryId: item.categoryId,
      title: item.title,
      note: item.note ?? 'مصروف متكرر (${item.frequency.labelAr})',
      date: dueDate,
    );
    final updated = item.copyWith(
      nextDueDate: item.advanceDate(dueDate),
      lastLoggedDate: dueDate,
    );
    await _repository.update(updated);
    _items = await _repository.getAll();
    notifyListeners();
  }

  Future<void> skipDueOccurrence(RecurringExpenseModel item) async {
    final dueDate = _dayOnly(item.nextDueDate);
    final updated = item.copyWith(nextDueDate: item.advanceDate(dueDate));
    await _repository.update(updated);
    _items = await _repository.getAll();
    notifyListeners();
  }

  Future<List<RecurringExpenseModel>> getAllForBackup() =>
      _repository.getAllForBackup();

  Future<void> restoreAll(List<RecurringExpenseModel> items) async {
    await _repository.restoreAll(items);
    _items = await _repository.getAll();
    _isLoaded = true;
    notifyListeners();
  }
}
