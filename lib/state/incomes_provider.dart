import 'package:flutter/foundation.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/data/repositories/income_repository.dart';

/// Manages salary, allowance, bonus, incentive, advance, and extra balance
/// entries synchronized with the active viewing period.
class IncomesProvider extends ChangeNotifier {
  IncomesProvider(
    this._repository, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final IncomeRepository _repository;
  final DateTime Function() _clock;

  DatePeriodRange? _currentRange;
  List<IncomeModel> _incomes = <IncomeModel>[];
  bool _isLoading = false;

  List<IncomeModel> get incomes => List.unmodifiable(_incomes);
  bool get isLoading => _isLoading;

  double get totalIncome =>
      _incomes.fold<double>(0.0, (sum, item) => sum + item.amount);

  Map<IncomeType, double> get totalsByType {
    final map = <IncomeType, double>{};
    for (final item in _incomes) {
      map[item.type] = (map[item.type] ?? 0.0) + item.amount;
    }
    return map;
  }

  void syncRange(DatePeriodRange range) {
    if (_currentRange == range) return;
    _currentRange = range;
    Future.microtask(load);
  }

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();
    try {
      _incomes = await _repository.getIncomes(
        start: _currentRange?.start,
        end: _currentRange?.end,
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<IncomeModel> addIncome({
    required double amount,
    required IncomeType type,
    String title = '',
    String? note,
    DateTime? date,
    String? memberUid,
    String? memberName,
    String? familyId,
    String? remoteId,
  }) async {
    final now = _clock();
    final created = await _repository.insert(
      IncomeModel(
        amount: amount,
        type: type,
        title: title.trim(),
        note: (note != null && note.trim().isNotEmpty) ? note.trim() : null,
        date: date ?? now,
        createdAt: now,
        updatedAt: now,
        memberUid: memberUid,
        memberName: memberName,
        familyId: familyId,
        remoteId: remoteId,
      ),
    );
    await load();
    return created;
  }

  Future<void> updateIncome(IncomeModel income) async {
    await _repository.update(income.copyWith(updatedAt: _clock()));
    await load();
  }

  Future<void> deleteIncome(int id) async {
    await _repository.delete(id);
    await load();
  }

  Future<List<IncomeModel>> getAllForBackup() => _repository.getAllForBackup();

  Future<void> restoreAll(List<IncomeModel> incomes) async {
    await _repository.restoreAll(incomes);
    await load();
  }

  /// Sums all locally recorded incomes in `[start, end)` for reconciliation.
  Future<double> totalIncomesBetween(DateTime start, DateTime end) async {
    final rows = await _repository.getIncomes(start: start, end: end);
    return rows.fold<double>(0.0, (sum, i) => sum + i.amount);
  }
}
