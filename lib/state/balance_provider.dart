import 'package:flutter/foundation.dart';
import 'package:masarify/core/constants/asset_units.dart';
import 'package:masarify/core/utils/balance_analytics.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:masarify/data/repositories/balance_repository.dart';

/// Manages configurable daily balance accounts, daily snapshots, chart filter
/// state, same-week cross-month comparisons, and backup/restore helpers.
class BalanceProvider extends ChangeNotifier {
  BalanceProvider(
    this._repository, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    final now = _clock();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _activeMonth = MonthKey.fromDate(now);
    _selectedWeekOfMonth = BalanceAnalytics.weekOfMonthForDay(now.day);
  }

  final BalanceRepository _repository;
  final DateTime Function() _clock;

  List<BalanceAccount> _allAccounts = <BalanceAccount>[];
  List<DailyBalanceSnapshot> _snapshots = <DailyBalanceSnapshot>[];
  bool _isLoading = false;

  late DateTime _selectedDate;
  BalanceChartMode _chartMode = BalanceChartMode.dailyCurve;
  BalanceChartMetric _metric = BalanceChartMetric.finalNet;
  int? _selectedAccountId;
  BalanceRangePreset _rangePreset = BalanceRangePreset.singleMonth;
  late MonthKey _activeMonth;
  Set<MonthKey> _customMonths = <MonthKey>{};
  late int _selectedWeekOfMonth;
  WeekAggregation _weekAggregation = WeekAggregation.average;
  int _weekCompareCount = 6;
  bool _showDualLineOverlay = true;

  List<BalanceAccount> get allAccounts => List.unmodifiable(_allAccounts);
  List<BalanceAccount> get activeAccounts =>
      _allAccounts.where((a) => !a.isArchived).toList(growable: false);
  List<BalanceAccount> get archivedAccounts =>
      _allAccounts.where((a) => a.isArchived).toList(growable: false);
  List<DailyBalanceSnapshot> get snapshots => List.unmodifiable(_snapshots);
  bool get isLoading => _isLoading;

  DateTime get selectedDate => _selectedDate;
  String get selectedDateKey => DailyBalanceSnapshot.formatDateKey(_selectedDate);
  BalanceChartMode get chartMode => _chartMode;
  BalanceChartMetric get metric => _metric;
  int? get selectedAccountId => _selectedAccountId;
  BalanceRangePreset get rangePreset => _rangePreset;
  MonthKey get activeMonth => _activeMonth;
  Set<MonthKey> get customMonths => Set.unmodifiable(_customMonths);
  int get selectedWeekOfMonth => _selectedWeekOfMonth;
  WeekAggregation get weekAggregation => _weekAggregation;
  int get weekCompareCount => _weekCompareCount;
  bool get showDualLineOverlay => _showDualLineOverlay;

  DailyBalanceSnapshot? get selectedDateSnapshot =>
      snapshotForDateKey(selectedDateKey);

  DailyBalanceSnapshot? get latestSnapshot =>
      _snapshots.isEmpty ? null : _snapshots.last;

  bool get hasLoggedToday {
    final todayKey = DailyBalanceSnapshot.formatDateKey(_clock());
    return snapshotForDateKey(todayKey) != null;
  }

  DailyBalanceSnapshot? snapshotForDateKey(String dateKey) {
    for (final s in _snapshots) {
      if (s.dateKey == dateKey) return s;
    }
    return null;
  }

  DailyBalanceSnapshot? previousSnapshotBefore(String dateKey) {
    for (var i = _snapshots.length - 1; i >= 0; i--) {
      if (_snapshots[i].dateKey.compareTo(dateKey) < 0) {
        return _snapshots[i];
      }
    }
    return null;
  }

  List<MonthKey> get availableMonths =>
      BalanceAnalytics.availableMonths(_snapshots, now: _clock());

  List<DailyBalanceSnapshot> get filteredSnapshots =>
      BalanceAnalytics.filterSnapshotsByRange(
        _snapshots,
        preset: _rangePreset,
        activeMonth: _activeMonth,
        customMonths: _customMonths,
        referenceNow: DateTime(_activeMonth.year, _activeMonth.month, 1),
      );

  List<BalancePoint> get dailySeries => BalanceAnalytics.buildDailySeries(
        BalanceAnalytics.filterSnapshotsByRange(
          _snapshots,
          preset: _rangePreset,
          activeMonth: _activeMonth,
          customMonths: _customMonths,
          referenceNow: DateTime(_activeMonth.year, _activeMonth.month, 1),
        ),
        metric: _metric,
        accountId: _selectedAccountId,
        includeWithoutCardOverlay: _showDualLineOverlay,
      );

  List<MonthKey> get activeWeekCompareMonths {
    if (_rangePreset == BalanceRangePreset.customMonths &&
        _customMonths.isNotEmpty) {
      final list = _customMonths.toList()..sort();
      return list;
    }
    final months = <MonthKey>[];
    for (var i = _weekCompareCount - 1; i >= 0; i--) {
      months.add(_activeMonth.addMonths(-i));
    }
    return months;
  }

  List<WeekMonthComparisonPoint> get sameWeekComparison =>
      BalanceAnalytics.buildSameWeekComparison(
        _snapshots,
        weekOfMonth: _selectedWeekOfMonth,
        months: activeWeekCompareMonths,
        metric: _metric,
        accountId: _selectedAccountId,
        aggregation: _weekAggregation,
      );

  BalancePeriodInsights get periodInsights =>
      BalanceAnalytics.computeInsights(dailySeries, _snapshots, now: _clock());

  List<AccountAllocationItem> get latestAllocation =>
      BalanceAnalytics.buildAllocation(latestSnapshot, _allAccounts);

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

  Future<void> _reloadInternal() async {
    _allAccounts = await _repository.getAccounts(includeArchived: true);
    _snapshots = await _repository.getSnapshots();
    _snapshots.sort((a, b) => a.dateKey.compareTo(b.dateKey));
    if (_selectedAccountId != null &&
        !_allAccounts.any((a) => a.id == _selectedAccountId)) {
      _selectedAccountId = activeAccounts.isNotEmpty ? activeAccounts.first.id : null;
    }
  }

  void setSelectedDate(DateTime date) {
    _selectedDate = DateTime(date.year, date.month, date.day);
    notifyListeners();
  }

  void stepSelectedDate(int daysDelta) {
    _selectedDate = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day + daysDelta,
    );
    notifyListeners();
  }

  void setChartMode(BalanceChartMode mode) {
    if (_chartMode == mode) return;
    _chartMode = mode;
    notifyListeners();
  }

  void setMetric(BalanceChartMetric metric, {int? accountId}) {
    _metric = metric;
    if (metric == BalanceChartMetric.singleAccount) {
      _selectedAccountId = accountId ??
          _selectedAccountId ??
          (activeAccounts.isNotEmpty ? activeAccounts.first.id : null);
    }
    notifyListeners();
  }

  void setRangePreset(BalanceRangePreset preset) {
    _rangePreset = preset;
    if (preset == BalanceRangePreset.customMonths && _customMonths.isEmpty) {
      _customMonths = <MonthKey>{_activeMonth};
    }
    notifyListeners();
  }

  void stepActiveMonth(int delta) {
    _activeMonth = _activeMonth.addMonths(delta);
    notifyListeners();
  }

  void toggleCustomMonth(MonthKey month) {
    final next = Set<MonthKey>.from(_customMonths);
    if (next.contains(month)) {
      if (next.length > 1) next.remove(month);
    } else {
      next.add(month);
    }
    _customMonths = next;
    _rangePreset = BalanceRangePreset.customMonths;
    notifyListeners();
  }

  void setSelectedWeekOfMonth(int week) {
    _selectedWeekOfMonth = week.clamp(1, 4);
    notifyListeners();
  }

  void setWeekAggregation(WeekAggregation aggregation) {
    _weekAggregation = aggregation;
    notifyListeners();
  }

  void setWeekCompareCount(int count) {
    _weekCompareCount = count;
    if (_rangePreset == BalanceRangePreset.customMonths) {
      _rangePreset = BalanceRangePreset.last6Months;
    }
    notifyListeners();
  }

  void setShowDualLineOverlay(bool value) {
    _showDualLineOverlay = value;
    notifyListeners();
  }

  /// Saves all active account values for [date] and persists any updated
  /// credit-card limits on their corresponding [BalanceAccount] definitions.
  Future<DailyBalanceSnapshot> saveDailyBalance({
    required DateTime date,
    required Map<int, double> amountsByAccountId,
    required Map<int, double> creditLimitsByAccountId,
    Map<int, double>? unitQuantitiesByAccountId,
    Map<int, double>? unitRatesByAccountId,
    String? note,
  }) async {
    final cleanDate = DateTime(date.year, date.month, date.day);
    final dateKey = DailyBalanceSnapshot.formatDateKey(cleanDate);
    final now = _clock();
    final active = activeAccounts;

    final entries = <DailyBalanceEntry>[];
    for (final acc in active) {
      final id = acc.id;
      if (id == null) continue;
      final amount = amountsByAccountId[id] ?? 0.0;
      final limit = acc.isCreditCard
          ? (creditLimitsByAccountId[id] ?? acc.creditLimit).clamp(0.0, 1e9)
          : 0.0;

      if (acc.isCreditCard && (limit - acc.creditLimit).abs() > 0.001) {
        await _repository.updateAccount(acc.copyWith(creditLimit: limit));
      }

      entries.add(
        DailyBalanceEntry(
          accountId: id,
          accountNameSnapshot: acc.name,
          kindSnapshot: acc.kind,
          amount: amount,
          creditLimitSnapshot: limit,
          unitCode: acc.isForeignOrGold ? acc.unitCode : AssetUnits.baseCode,
          unitQuantity:
              (acc.isForeignOrGold && unitQuantitiesByAccountId != null)
                  ? unitQuantitiesByAccountId[id]
                  : null,
          unitRateSnapshot: acc.isForeignOrGold
              ? ((unitRatesByAccountId != null
                      ? unitRatesByAccountId[id]
                      : null) ??
                  acc.unitRate)
              : 1.0,
        ),
      );
    }

    final saved = await _repository.saveSnapshot(
      DailyBalanceSnapshot(
        dateKey: dateKey,
        date: cleanDate,
        note: (note != null && note.trim().isNotEmpty) ? note.trim() : null,
        entries: entries,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await _reloadInternal();
    _activeMonth = MonthKey.fromDate(cleanDate);
    notifyListeners();
    return saved;
  }

  Future<void> deleteSnapshot(String dateKey) async {
    await _repository.deleteSnapshot(dateKey);
    await _reloadInternal();
    notifyListeners();
  }

  Future<BalanceAccount> addAccount({
    required String name,
    required BalanceAccountKind kind,
    required String iconKey,
    required int colorValue,
    double creditLimit = 0.0,
    bool autoSyncFamilyAllowance = false,
    int? statementDay,
    int? dueDay,
    double monthlyInstallment = 0.0,
    double targetAmount = 0.0,
    DateTime? targetDate,
    double investedCapital = 0.0,
    String unitCode = AssetUnits.baseCode,
    double unitRate = 1.0,
  }) async {
    final isCard = kind == BalanceAccountKind.creditCard;
    final created = await _repository.insertAccount(
      BalanceAccount(
        name: name.trim(),
        kind: kind,
        iconKey: iconKey,
        colorValue: colorValue,
        creditLimit: isCard ? creditLimit.clamp(0.0, 1e9) : 0.0,
        isDefault: false,
        isArchived: false,
        autoSyncFamilyAllowance: isCard ? false : autoSyncFamilyAllowance,
        statementDay: isCard ? statementDay : null,
        dueDay: dueDay,
        monthlyInstallment:
            isCard ? 0.0 : (monthlyInstallment < 0 ? 0.0 : monthlyInstallment),
        targetAmount: targetAmount < 0 ? 0.0 : targetAmount,
        targetDate: targetDate,
        investedCapital: investedCapital < 0 ? 0.0 : investedCapital,
        unitCode: isCard ? AssetUnits.baseCode : unitCode,
        unitRate: isCard || !AssetUnits.isForeignOrGold(unitCode)
            ? 1.0
            : (unitRate > 0 ? unitRate : 1.0),
      ),
    );
    await _reloadInternal();
    notifyListeners();
    return created;
  }

  Future<void> updateAccount(BalanceAccount account) async {
    await _repository.updateAccount(account);
    await _reloadInternal();
    notifyListeners();
  }

  /// Drag-and-drop reorder matching `SliverReorderableList.onReorderItem`.
  Future<void> reorderAccounts(int oldIndex, int newIndex) async {
    final active = activeAccounts.toList();
    if (oldIndex < 0 || oldIndex >= active.length) return;
    if (newIndex < 0 || newIndex >= active.length || oldIndex == newIndex) {
      return;
    }
    final moved = active.removeAt(oldIndex);
    active.insert(newIndex, moved);
    await _persistActiveOrder(active);
  }

  Future<void> moveAccount(int id, {required bool moveUp}) async {
    final active = activeAccounts.toList();
    final idx = active.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    final target = moveUp ? idx - 1 : idx + 1;
    if (target < 0 || target >= active.length) return;
    final item = active.removeAt(idx);
    active.insert(target, item);
    await _persistActiveOrder(active);
  }

  Future<void> _persistActiveOrder(List<BalanceAccount> orderedActive) async {
    final orderedIds = orderedActive
        .map((a) => a.id)
        .whereType<int>()
        .toList(growable: false);

    final archived = archivedAccounts;
    _allAccounts = <BalanceAccount>[
      for (var i = 0; i < orderedActive.length; i++)
        orderedActive[i].copyWith(sortOrder: i),
      ...archived,
    ];
    notifyListeners();

    await _repository.reorderAccounts(orderedIds);
    await _reloadInternal();
    notifyListeners();
  }

  Future<void> archiveAccount(int id, {required bool archived}) async {
    await _repository.archiveAccount(id, archived: archived);
    await _reloadInternal();
    notifyListeners();
  }

  Future<void> deleteAccount(int id) async {
    await _repository.deleteAccount(id);
    await _reloadInternal();
    notifyListeners();
  }

  Future<({List<BalanceAccount> accounts, List<DailyBalanceSnapshot> snapshots})>
      getAllForBackup() => _repository.getAllForBackup();

  Future<void> restoreAll(
    List<BalanceAccount> accounts,
    List<DailyBalanceSnapshot> snapshots,
  ) async {
    await _repository.restoreAll(accounts, snapshots);
    await _reloadInternal();
    notifyListeners();
  }
}
