import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/debt_model.dart';
import 'package:masarify/data/models/expense_filter.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';
import 'package:masarify/data/repositories/expense_repository.dart';

/// Aggregated spending summary for a single category inside the active view.
class CategoryBreakdownItem {
  const CategoryBreakdownItem({
    required this.category,
    required this.total,
    required this.percentage,
    required this.count,
  });

  final CategoryModel category;
  final double total;
  final double percentage;
  final int count;
}

/// A single bar bucket inside the reports trend chart.
class TrendBucket {
  const TrendBucket({
    required this.label,
    required this.amount,
    required this.date,
  });

  final String label;
  final double amount;
  final DateTime date;
}

/// Manages active period, search/filters, expense CRUD, analytics, and backup.
class ExpensesProvider extends ChangeNotifier {
  ExpensesProvider(
    this._repository, {
    DateTime Function()? clock,
    int initialMonthStartDay = 1,
    int initialWeekStartDay = DateTime.saturday,
  })  : _clock = clock ?? DateTime.now,
        _monthStartDay = initialMonthStartDay,
        _weekStartDay = initialWeekStartDay {
    _currentRange = DatePeriodCalculator.rangeForDate(
      _clock(),
      _periodType,
      monthStartDay: _monthStartDay,
      weekStartDay: _weekStartDay,
    );
  }

  final ExpenseRepository _repository;
  final DateTime Function() _clock;

  PeriodType _periodType = PeriodType.monthly;
  late DatePeriodRange _currentRange;
  ExpenseFilter _filter = const ExpenseFilter();
  List<ExpenseModel> _expenses = <ExpenseModel>[];
  List<ExpenseModel> _previousPeriodExpenses = <ExpenseModel>[];
  Map<int, CategoryModel> _categoriesById = <int, CategoryModel>{};
  int _monthStartDay;
  int _weekStartDay;
  bool _isLoading = false;

  /// Optional callback fired after expenses change (e.g. refresh category counts).
  VoidCallback? onExpensesChanged;

  /// Optional async callback fired after restoring a JSON backup.
  Future<void> Function()? onBackupRestored;

  PeriodType get periodType => _periodType;
  DatePeriodRange get currentRange => _currentRange;
  DatePeriodRange get previousPeriodRange =>
      DatePeriodCalculator.previousPeriod(
        _currentRange,
        monthStartDay: _monthStartDay,
        weekStartDay: _weekStartDay,
      );
  ExpenseFilter get filter => _filter;
  List<ExpenseModel> get expenses => List.unmodifiable(_expenses);
  List<ExpenseModel> get previousPeriodExpenses =>
      List.unmodifiable(_previousPeriodExpenses);
  bool get isLoading => _isLoading;
  int get monthStartDay => _monthStartDay;
  int get weekStartDay => _weekStartDay;

  /// Whether the displayed period contains "today".
  bool get isCurrentPeriod {
    final nowRange = DatePeriodCalculator.rangeForDate(
      _clock(),
      _periodType,
      monthStartDay: _monthStartDay,
      weekStartDay: _weekStartDay,
    );
    return _currentRange.start == nowRange.start &&
        _currentRange.end == nowRange.end;
  }

  /// Effective range for analytics and daily average calculation.
  int get activeDayCount {
    if (_filter.hasCustomDateRange) {
      if (_filter.customStartDate != null && _filter.customEndDate != null) {
        final s = DateTime.utc(
          _filter.customStartDate!.year,
          _filter.customStartDate!.month,
          _filter.customStartDate!.day,
        );
        final e = DateTime.utc(
          _filter.customEndDate!.year,
          _filter.customEndDate!.month,
          _filter.customEndDate!.day,
        );
        final diff = e.difference(s).inDays + 1;
        return diff < 1 ? 1 : diff;
      }
      if (_expenses.isEmpty) return 1;
      final dates = _expenses
          .map((e) => DateTime.utc(e.date.year, e.date.month, e.date.day))
          .toSet();
      return dates.length;
    }

    if (_periodType == PeriodType.daily) return 1;
    final now = _clock();
    if (_currentRange.contains(now)) {
      final startUtc = DateTime.utc(
        _currentRange.start.year,
        _currentRange.start.month,
        _currentRange.start.day,
      );
      final todayUtc = DateTime.utc(now.year, now.month, now.day);
      final elapsed = todayUtc.difference(startUtc).inDays + 1;
      return elapsed.clamp(1, _currentRange.dayCount);
    }
    return _currentRange.dayCount;
  }

  double get totalAmount =>
      _expenses.fold<double>(0.0, (sum, item) => sum + item.amount);

  int get transactionCount => _expenses.length;

  double get averagePerDay =>
      totalAmount == 0 ? 0.0 : totalAmount / activeDayCount;

  ExpenseModel? get highestExpense {
    if (_expenses.isEmpty) return null;
    var best = _expenses.first;
    for (final e in _expenses.skip(1)) {
      if (e.amount > best.amount) best = e;
    }
    return best;
  }

  /// Totals per category inside the currently loaded period/filter.
  Map<int, double> get spentByCategoryId {
    final totals = <int, double>{};
    for (final e in _expenses) {
      totals[e.categoryId] = (totals[e.categoryId] ?? 0.0) + e.amount;
    }
    return totals;
  }

  /// Sum of currently loaded expenses falling on today's local calendar date.
  double get todayTotal {
    final now = _clock();
    return _expenses
        .where(
          (e) =>
              e.date.year == now.year &&
              e.date.month == now.month &&
              e.date.day == now.day,
        )
        .fold<double>(0.0, (sum, e) => sum + e.amount);
  }

  /// Groups expenses by calendar day (preserving sort order for non-date sorts
  /// when appropriate; day keys ordered newest-first for standard chronological views).
  Map<DateTime, List<ExpenseModel>> get groupedByDay {
    final map = <DateTime, List<ExpenseModel>>{};
    for (final e in _expenses) {
      final key = DateTime(e.date.year, e.date.month, e.date.day);
      map.putIfAbsent(key, () => <ExpenseModel>[]).add(e);
    }
    final keys = map.keys.toList();
    if (_filter.sort == ExpenseSort.oldest) {
      keys.sort((a, b) => a.compareTo(b));
    } else if (_filter.sort == ExpenseSort.newest) {
      keys.sort((a, b) => b.compareTo(a));
    }
    return <DateTime, List<ExpenseModel>>{
      for (final k in keys) k: map[k]!,
    };
  }

  List<CategoryBreakdownItem> get categoryBreakdown {
    if (_expenses.isEmpty) return const <CategoryBreakdownItem>[];
    final totals = <int, double>{};
    final counts = <int, int>{};
    for (final e in _expenses) {
      totals[e.categoryId] = (totals[e.categoryId] ?? 0.0) + e.amount;
      counts[e.categoryId] = (counts[e.categoryId] ?? 0) + 1;
    }
    final grandTotal = totalAmount;
    final items = <CategoryBreakdownItem>[];
    for (final entry in totals.entries) {
      final cat = _categoriesById[entry.key] ??
          CategoryModel(
            id: entry.key,
            name: 'غير مصنف',
            iconKey: 'other',
            colorValue: 0xFF64748B,
          );
      final pct = grandTotal <= 0 ? 0.0 : (entry.value / grandTotal) * 100.0;
      items.add(
        CategoryBreakdownItem(
          category: cat,
          total: entry.value,
          percentage: pct,
          count: counts[entry.key] ?? 0,
        ),
      );
    }
    items.sort((a, b) => b.total.compareTo(a.total));
    return items;
  }

  List<TrendBucket> get trendBuckets {
    if (_expenses.isEmpty) return const <TrendBucket>[];

    switch (_periodType) {
      case PeriodType.daily:
        // Group into 4-hour blocks for a clear intraday distribution.
        final labels = <String>[
          '0-4',
          '4-8',
          '8-12',
          '12-16',
          '16-20',
          '20-24',
        ];
        final totals = List<double>.filled(6, 0.0);
        for (final e in _expenses) {
          final bucket = (e.date.hour ~/ 4).clamp(0, 5);
          totals[bucket] += e.amount;
        }
        return List<TrendBucket>.generate(
          6,
          (i) => TrendBucket(
            label: labels[i],
            amount: totals[i],
            date: _currentRange.start.add(Duration(hours: i * 4)),
          ),
        );

      case PeriodType.weekly:
        final buckets = <TrendBucket>[];
        for (var i = 0; i < 7; i++) {
          final day = DateTime(
            _currentRange.start.year,
            _currentRange.start.month,
            _currentRange.start.day + i,
          );
          final sum = _expenses
              .where(
                (e) =>
                    e.date.year == day.year &&
                    e.date.month == day.month &&
                    e.date.day == day.day,
              )
              .fold<double>(0.0, (acc, e) => acc + e.amount);
          final shortDay = DatePeriodCalculator.weekdayName(day.weekday);
          buckets.add(TrendBucket(label: shortDay, amount: sum, date: day));
        }
        return buckets;

      case PeriodType.monthly:
        final days = _currentRange.dayCount;
        final buckets = <TrendBucket>[];
        for (var i = 0; i < days; i++) {
          final day = DateTime(
            _currentRange.start.year,
            _currentRange.start.month,
            _currentRange.start.day + i,
          );
          final sum = _expenses
              .where(
                (e) =>
                    e.date.year == day.year &&
                    e.date.month == day.month &&
                    e.date.day == day.day,
              )
              .fold<double>(0.0, (acc, e) => acc + e.amount);
          buckets.add(
            TrendBucket(
              label: '${day.day}',
              amount: sum,
              date: day,
            ),
          );
        }
        return buckets;

      case PeriodType.yearly:
        final buckets = <TrendBucket>[];
        for (var m = 1; m <= 12; m++) {
          final sum = _expenses
              .where(
                (e) =>
                    e.date.year == _currentRange.start.year &&
                    e.date.month == m,
              )
              .fold<double>(0.0, (acc, e) => acc + e.amount);
          buckets.add(
            TrendBucket(
              label: '$m',
              amount: sum,
              date: DateTime(_currentRange.start.year, m, 1),
            ),
          );
        }
        return buckets;
    }
  }

  /// Updates the cached category lookup map used during Arabic search & reports.
  void syncCategories(Map<int, CategoryModel> byId) {
    final changed = !mapEquals(_categoriesById, byId);
    _categoriesById = Map<int, CategoryModel>.from(byId);
    if (changed) {
      Future.microtask(loadExpenses);
    }
  }

  /// Syncs billing start day and week start day when settings change.
  void syncSettings({
    required int monthStartDay,
    required int weekStartDay,
  }) {
    final clampedMonthStart = monthStartDay.clamp(1, 31);
    if (clampedMonthStart == _monthStartDay && weekStartDay == _weekStartDay) {
      return;
    }
    _monthStartDay = clampedMonthStart;
    _weekStartDay = weekStartDay;
    _currentRange = DatePeriodCalculator.rangeForDate(
      _clock(),
      _periodType,
      monthStartDay: _monthStartDay,
      weekStartDay: _weekStartDay,
    );
    Future.microtask(loadExpenses);
  }

  Future<void> loadExpenses() async {
    _isLoading = true;
    notifyListeners();
    try {
      _expenses = await _repository.getExpenses(
        start: _currentRange.start,
        end: _currentRange.end,
        filter: _filter,
        categoriesById: _categoriesById,
      );
      if (!_filter.hasCustomDateRange) {
        final prevRange = previousPeriodRange;
        _previousPeriodExpenses = await _repository.getExpenses(
          start: prevRange.start,
          end: prevRange.end,
          categoriesById: _categoriesById,
        );
      } else {
        _previousPeriodExpenses = <ExpenseModel>[];
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setPeriodType(PeriodType type) async {
    if (_periodType == type && !_filter.hasCustomDateRange) return;
    _periodType = type;
    _filter = _filter.copyWith(
      clearCustomStartDate: true,
      clearCustomEndDate: true,
    );
    _currentRange = DatePeriodCalculator.rangeForDate(
      _clock(),
      _periodType,
      monthStartDay: _monthStartDay,
      weekStartDay: _weekStartDay,
    );
    await loadExpenses();
  }

  Future<void> goToPreviousPeriod() async {
    _filter = _filter.copyWith(
      clearCustomStartDate: true,
      clearCustomEndDate: true,
    );
    _currentRange = DatePeriodCalculator.previousPeriod(
      _currentRange,
      monthStartDay: _monthStartDay,
      weekStartDay: _weekStartDay,
    );
    await loadExpenses();
  }

  Future<void> goToNextPeriod() async {
    _filter = _filter.copyWith(
      clearCustomStartDate: true,
      clearCustomEndDate: true,
    );
    _currentRange = DatePeriodCalculator.nextPeriod(
      _currentRange,
      monthStartDay: _monthStartDay,
      weekStartDay: _weekStartDay,
    );
    await loadExpenses();
  }

  Future<void> goToCurrentPeriod() async {
    _filter = _filter.copyWith(
      clearCustomStartDate: true,
      clearCustomEndDate: true,
    );
    _currentRange = DatePeriodCalculator.rangeForDate(
      _clock(),
      _periodType,
      monthStartDay: _monthStartDay,
      weekStartDay: _weekStartDay,
    );
    await loadExpenses();
  }

  Future<void> setSearchQuery(String query) async {
    if (_filter.searchQuery == query) return;
    _filter = _filter.copyWith(searchQuery: query);
    await loadExpenses();
  }

  Future<void> updateFilter(ExpenseFilter nextFilter) async {
    _filter = nextFilter;
    await loadExpenses();
  }

  Future<void> clearFilters({bool keepSearch = false}) async {
    _filter = _filter.cleared(keepSearch: keepSearch);
    await loadExpenses();
  }

  Future<void> filterByCategory(int categoryId) async {
    _filter = _filter.copyWith(categoryIds: <int>{categoryId});
    await loadExpenses();
  }

  Future<void> toggleCategoryFilter(int categoryId) async {
    final next = Set<int>.from(_filter.categoryIds);
    if (next.contains(categoryId)) {
      next.remove(categoryId);
    } else {
      next.add(categoryId);
    }
    _filter = _filter.copyWith(categoryIds: next);
    await loadExpenses();
  }

  Future<ExpenseModel> addExpense({
    required double amount,
    required int categoryId,
    String title = '',
    String? note,
    String? calculationExpression,
    DateTime? date,
    String? receiptImagePath,
  }) async {
    final now = _clock();
    final trimmedReceipt = receiptImagePath?.trim();
    final created = await _repository.insert(
      ExpenseModel(
        amount: amount,
        categoryId: categoryId,
        title: title.trim(),
        note: (note != null && note.trim().isNotEmpty) ? note.trim() : null,
        calculationExpression: (calculationExpression != null &&
                calculationExpression.trim().isNotEmpty)
            ? calculationExpression.trim()
            : null,
        date: date ?? now,
        createdAt: now,
        updatedAt: now,
        receiptImagePath:
            (trimmedReceipt != null && trimmedReceipt.isNotEmpty)
                ? trimmedReceipt
                : null,
      ),
    );
    await loadExpenses();
    onExpensesChanged?.call();
    return created;
  }

  Future<void> updateExpense(ExpenseModel expense) async {
    final updated = expense.copyWith(updatedAt: _clock());
    await _repository.update(updated);
    await loadExpenses();
    onExpensesChanged?.call();
  }

  Future<void> deleteExpense(int id) async {
    await _repository.delete(id);
    await loadExpenses();
    onExpensesChanged?.call();
  }

  Future<void> restoreExpense(ExpenseModel expense) async {
    await _repository.insert(expense);
    await loadExpenses();
    onExpensesChanged?.call();
  }

  /// Sums all locally recorded expenses in `[start, end)` for reconciliation.
  Future<double> totalExpensesBetween(DateTime start, DateTime end) async {
    final rows = await _repository.getExpenses(start: start, end: end);
    return rows.fold<double>(0.0, (sum, e) => sum + e.amount);
  }

  /// Builds a full backup v5 payload including optional incomes, settings,
  /// balance accounts, daily balance snapshots, recurring expenses, and debts.
  Future<({
    String json,
    int categoriesCount,
    int expensesCount,
    int incomesCount,
  })> exportBackupBundle({
    List<IncomeModel> incomes = const <IncomeModel>[],
    Map<String, dynamic>? settingsJson,
    List<BalanceAccount> balanceAccounts = const <BalanceAccount>[],
    List<DailyBalanceSnapshot> balanceSnapshots = const <DailyBalanceSnapshot>[],
    List<RecurringExpenseModel> recurringExpenses =
        const <RecurringExpenseModel>[],
    List<DebtModel> debts = const <DebtModel>[],
    List<DebtPaymentModel> debtPayments = const <DebtPaymentModel>[],
  }) async {
    final data = await _repository.getAllForBackup();
    final payload = <String, dynamic>{
      'app': 'masarify',
      'version': 5,
      'exportedAt': _clock().toIso8601String(),
      'categories': data.categories.map((c) => c.toJson()).toList(),
      'expenses': data.expenses.map((e) => e.toJson()).toList(),
      'incomes': incomes.map((i) => i.toJson()).toList(),
      'balanceAccounts': balanceAccounts.map((a) => a.toJson()).toList(),
      'balanceSnapshots': balanceSnapshots.map((s) => s.toJson()).toList(),
      'recurringExpenses': recurringExpenses.map((r) => r.toJson()).toList(),
      'debts': debts.map((d) => d.toJson()).toList(),
      'debtPayments': debtPayments.map((p) => p.toJson()).toList(),
      'settings': ?settingsJson,
    };
    return (
      json: const JsonEncoder.withIndent('  ').convert(payload),
      categoriesCount: data.categories.length,
      expensesCount: data.expenses.length,
      incomesCount: incomes.length,
    );
  }

  /// Exports all categories, expenses, optional incomes/settings, daily balances, recurring rules, and debts as JSON.
  Future<String> exportBackupJson({
    List<IncomeModel> incomes = const <IncomeModel>[],
    Map<String, dynamic>? settingsJson,
    List<BalanceAccount> balanceAccounts = const <BalanceAccount>[],
    List<DailyBalanceSnapshot> balanceSnapshots = const <DailyBalanceSnapshot>[],
    List<RecurringExpenseModel> recurringExpenses =
        const <RecurringExpenseModel>[],
    List<DebtModel> debts = const <DebtModel>[],
    List<DebtPaymentModel> debtPayments = const <DebtPaymentModel>[],
  }) async {
    final bundle = await exportBackupBundle(
      incomes: incomes,
      settingsJson: settingsJson,
      balanceAccounts: balanceAccounts,
      balanceSnapshots: balanceSnapshots,
      recurringExpenses: recurringExpenses,
      debts: debts,
      debtPayments: debtPayments,
    );
    return bundle.json;
  }

  /// Validates and restores a v1, v2, v3, v4, or v5 JSON backup.
  Future<({
    int categoriesCount,
    int expensesCount,
    int incomesCount,
  })> importBackupJson(
    String rawJson, {
    Future<void> Function(List<IncomeModel> incomes)? onRestoreIncomes,
    Future<void> Function(Map<String, dynamic> settingsJson)? onRestoreSettings,
    Future<void> Function(
      List<BalanceAccount> accounts,
      List<DailyBalanceSnapshot> snapshots,
    )? onRestoreBalance,
    Future<void> Function(List<RecurringExpenseModel> items)?
        onRestoreRecurring,
    Future<void> Function(
      List<DebtModel> debts,
      List<DebtPaymentModel> payments,
    )? onRestoreDebts,
  }) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('صيغة النسخة الاحتياطية غير صالحة');
    }
    final rawCategories = decoded['categories'];
    final rawExpenses = decoded['expenses'];
    if (rawCategories is! List || rawExpenses is! List) {
      throw const FormatException('البيانات غير مكتملة في النسخة الاحتياطية');
    }

    final categories = rawCategories
        .whereType<Map<String, dynamic>>()
        .map(CategoryModel.fromJson)
        .toList();
    if (categories.isEmpty) {
      throw const FormatException('لا توجد أقسام في النسخة الاحتياطية');
    }
    final validCategoryIds = categories.map((c) => c.id).toSet();
    final expenses = rawExpenses
        .whereType<Map<String, dynamic>>()
        .map(ExpenseModel.fromJson)
        .where((e) => validCategoryIds.contains(e.categoryId))
        .toList();

    final rawIncomes = decoded['incomes'];
    final incomes = rawIncomes is List
        ? rawIncomes
            .whereType<Map<String, dynamic>>()
            .map(IncomeModel.fromJson)
            .toList()
        : <IncomeModel>[];

    final rawBalanceAccounts = decoded['balanceAccounts'];
    final rawBalanceSnapshots = decoded['balanceSnapshots'];
    final balanceAccounts = rawBalanceAccounts is List
        ? rawBalanceAccounts
            .whereType<Map<String, dynamic>>()
            .map(BalanceAccount.fromJson)
            .toList()
        : <BalanceAccount>[];
    final balanceSnapshots = rawBalanceSnapshots is List
        ? rawBalanceSnapshots
            .whereType<Map<String, dynamic>>()
            .map(DailyBalanceSnapshot.fromJson)
            .toList()
        : <DailyBalanceSnapshot>[];

    final rawRecurring = decoded['recurringExpenses'];
    final recurring = rawRecurring is List
        ? rawRecurring
            .whereType<Map<String, dynamic>>()
            .map(RecurringExpenseModel.fromJson)
            .where((r) => validCategoryIds.contains(r.categoryId))
            .toList()
        : <RecurringExpenseModel>[];

    final rawDebts = decoded['debts'];
    final rawDebtPayments = decoded['debtPayments'];
    final debts = rawDebts is List
        ? rawDebts
            .whereType<Map<String, dynamic>>()
            .map(DebtModel.fromJson)
            .toList()
        : <DebtModel>[];
    final debtPayments = rawDebtPayments is List
        ? rawDebtPayments
            .whereType<Map<String, dynamic>>()
            .map(DebtPaymentModel.fromJson)
            .toList()
        : <DebtPaymentModel>[];

    await _repository.restoreFromBackup(categories, expenses);
    if (onRestoreIncomes != null && rawIncomes is List) {
      await onRestoreIncomes(incomes);
    }
    if (onRestoreRecurring != null && rawRecurring is List) {
      await onRestoreRecurring(recurring);
    }
    if (onRestoreBalance != null &&
        rawBalanceAccounts is List &&
        balanceAccounts.isNotEmpty) {
      await onRestoreBalance(balanceAccounts, balanceSnapshots);
    }
    if (onRestoreDebts != null && rawDebts is List) {
      await onRestoreDebts(debts, debtPayments);
    }
    final rawSettings = decoded['settings'];
    if (onRestoreSettings != null && rawSettings is Map<String, dynamic>) {
      await onRestoreSettings(rawSettings);
    }
    if (onBackupRestored != null) {
      await onBackupRestored!();
    }
    await loadExpenses();
    onExpensesChanged?.call();
    return (
      categoriesCount: categories.length,
      expensesCount: expenses.length,
      incomesCount: incomes.length,
    );
  }
}
