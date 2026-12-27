import 'dart:math' as math;

import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/balance_models.dart';

enum BalanceChartMode {
  dailyCurve('مخطط الأيام'),
  sameWeekAcrossMonths('نفس الأسبوع'),
  assetDistribution('التوزيع');

  const BalanceChartMode(this.labelAr);
  final String labelAr;
}

enum BalanceChartMetric {
  finalNet('الصافي النهائي'),
  withoutCreditCard('بدون الفيزا'),
  creditCardDebt('مديونية الفيزا'),
  singleAccount('قسم محدد');

  const BalanceChartMetric(this.labelAr);
  final String labelAr;
}

enum BalanceRangePreset {
  singleMonth('شهر محدد'),
  last3Months('3 شهور'),
  last6Months('6 شهور'),
  last12Months('سنة'),
  customMonths('شهور مخصصة');

  const BalanceRangePreset(this.labelAr);
  final String labelAr;
}

enum WeekAggregation {
  average('المتوسط'),
  closing('آخر يوم'),
  max('الأعلى'),
  min('الأقل');

  const WeekAggregation(this.labelAr);
  final String labelAr;
}

/// Comparable `(year, month)` key for monthly filtering and cross-month charts.
class MonthKey implements Comparable<MonthKey> {
  const MonthKey(this.year, this.month);

  final int year;
  final int month;

  factory MonthKey.fromDate(DateTime d) => MonthKey(d.year, d.month);

  MonthKey addMonths(int delta) {
    final total = year * 12 + (month - 1) + delta;
    return MonthKey(total ~/ 12, (total % 12) + 1);
  }

  int get monthIndex => year * 12 + (month - 1);

  String get labelAr => '${DatePeriodCalculator.arabicMonths[month - 1]} $year';

  String get shortLabelAr => DatePeriodCalculator.arabicMonths[month - 1];

  @override
  int compareTo(MonthKey other) => monthIndex.compareTo(other.monthIndex);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MonthKey && other.year == year && other.month == month);

  @override
  int get hashCode => Object.hash(year, month);
}

class BalancePoint {
  const BalancePoint({
    required this.date,
    required this.dateKey,
    required this.primaryValue,
    this.secondaryValue,
    required this.totalWithoutCard,
    required this.cardDebt,
    required this.finalNet,
    this.deltaFromPrevious,
  });

  final DateTime date;
  final String dateKey;
  final double primaryValue;
  final double? secondaryValue;
  final double totalWithoutCard;
  final double cardDebt;
  final double finalNet;
  final double? deltaFromPrevious;
}

class WeekMonthComparisonPoint {
  const WeekMonthComparisonPoint({
    required this.month,
    required this.weekOfMonth,
    required this.value,
    required this.average,
    required this.closing,
    required this.minVal,
    required this.maxVal,
    required this.recordedDays,
    this.deltaFromPrevMonth,
    this.deltaPercent,
  });

  final MonthKey month;
  final int weekOfMonth;
  final double value;
  final double average;
  final double closing;
  final double minVal;
  final double maxVal;
  final int recordedDays;
  final double? deltaFromPrevMonth;
  final double? deltaPercent;

  bool get hasData => recordedDays > 0;
}

class BalancePeriodInsights {
  const BalancePeriodInsights({
    required this.recordedDays,
    required this.latestValue,
    required this.periodChange,
    this.periodChangePercent,
    required this.maxValue,
    this.maxDate,
    required this.minValue,
    this.minDate,
    required this.averageValue,
    required this.currentStreakDays,
  });

  final int recordedDays;
  final double latestValue;
  final double periodChange;
  final double? periodChangePercent;
  final double maxValue;
  final DateTime? maxDate;
  final double minValue;
  final DateTime? minDate;
  final double averageValue;
  final int currentStreakDays;
}

class AccountAllocationItem {
  const AccountAllocationItem({
    required this.accountId,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    required this.amount,
    required this.debt,
    required this.creditLimit,
    required this.sharePercent,
  });

  final int accountId;
  final String name;
  final BalanceAccountKind kind;
  final String iconKey;
  final int colorValue;
  final double amount;
  final double debt;
  final double creditLimit;
  final double sharePercent;
}

/// Pure-Dart analytics engine for daily balance curves, same-week cross-month
/// comparisons, period insights, and account distribution breakdowns.
class BalanceAnalytics {
  BalanceAnalytics._();

  /// Week-of-month labels (1–4).
  static String weekLabelAr(int weekOfMonth) {
    return switch (weekOfMonth) {
      1 => 'الأسبوع 1 (1–7)',
      2 => 'الأسبوع 2 (8–14)',
      3 => 'الأسبوع 3 (15–21)',
      _ => 'الأسبوع 4 (22–31)',
    };
  }

  static int weekOfMonthForDay(int day) {
    if (day <= 7) return 1;
    if (day <= 14) return 2;
    if (day <= 21) return 3;
    return 4;
  }

  static double extractMetric(
    DailyBalanceSnapshot snap,
    BalanceChartMetric metric, {
    int? accountId,
  }) {
    return switch (metric) {
      BalanceChartMetric.finalNet => snap.finalNetTotal,
      BalanceChartMetric.withoutCreditCard => snap.totalWithoutCreditCard,
      BalanceChartMetric.creditCardDebt => snap.totalCreditCardDebt,
      BalanceChartMetric.singleAccount =>
        accountId == null ? 0.0 : snap.valueForAccount(accountId),
    };
  }

  /// Returns chronologically sorted snapshots filtered by the selected preset.
  static List<DailyBalanceSnapshot> filterSnapshotsByRange(
    List<DailyBalanceSnapshot> all, {
    required BalanceRangePreset preset,
    required MonthKey activeMonth,
    Set<MonthKey> customMonths = const <MonthKey>{},
    DateTime? referenceNow,
  }) {
    final anchorMonth = referenceNow != null
        ? MonthKey.fromDate(referenceNow)
        : activeMonth;

    final filtered = all.where((snap) {
      final mk = MonthKey.fromDate(snap.date);
      return switch (preset) {
        BalanceRangePreset.singleMonth => mk == activeMonth,
        BalanceRangePreset.last3Months =>
          mk.monthIndex >= anchorMonth.addMonths(-2).monthIndex &&
              mk.monthIndex <= anchorMonth.monthIndex,
        BalanceRangePreset.last6Months =>
          mk.monthIndex >= anchorMonth.addMonths(-5).monthIndex &&
              mk.monthIndex <= anchorMonth.monthIndex,
        BalanceRangePreset.last12Months =>
          mk.monthIndex >= anchorMonth.addMonths(-11).monthIndex &&
              mk.monthIndex <= anchorMonth.monthIndex,
        BalanceRangePreset.customMonths =>
          customMonths.isEmpty ? mk == activeMonth : customMonths.contains(mk),
      };
    }).toList();

    filtered.sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return filtered;
  }

  /// Builds daily points with period deltas and optional secondary overlay.
  static List<BalancePoint> buildDailySeries(
    List<DailyBalanceSnapshot> filtered, {
    required BalanceChartMetric metric,
    int? accountId,
    bool includeWithoutCardOverlay = false,
  }) {
    final sorted = List<DailyBalanceSnapshot>.from(filtered)
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));

    final points = <BalancePoint>[];
    double? prev;
    for (final snap in sorted) {
      final primary = extractMetric(snap, metric, accountId: accountId);
      final delta = prev == null ? null : primary - prev;
      final secondary =
          (includeWithoutCardOverlay && metric == BalanceChartMetric.finalNet)
              ? snap.totalWithoutCreditCard
              : null;
      points.add(
        BalancePoint(
          date: snap.date,
          dateKey: snap.dateKey,
          primaryValue: primary,
          secondaryValue: secondary,
          totalWithoutCard: snap.totalWithoutCreditCard,
          cardDebt: snap.totalCreditCardDebt,
          finalNet: snap.finalNetTotal,
          deltaFromPrevious: delta,
        ),
      );
      prev = primary;
    }
    return points;
  }

  /// Compares the same week-of-month (1..4) across the given ordered [months].
  static List<WeekMonthComparisonPoint> buildSameWeekComparison(
    List<DailyBalanceSnapshot> all, {
    required int weekOfMonth,
    required List<MonthKey> months,
    required BalanceChartMetric metric,
    int? accountId,
    WeekAggregation aggregation = WeekAggregation.average,
  }) {
    final safeWeek = weekOfMonth.clamp(1, 4);
    final orderedMonths = List<MonthKey>.from(months)..sort();
    final results = <WeekMonthComparisonPoint>[];
    double? prevValidValue;

    for (final mk in orderedMonths) {
      final bucket = all.where((snap) {
        final smk = MonthKey.fromDate(snap.date);
        return smk == mk && weekOfMonthForDay(snap.date.day) == safeWeek;
      }).toList()
        ..sort((a, b) => a.dateKey.compareTo(b.dateKey));

      if (bucket.isEmpty) {
        results.add(
          WeekMonthComparisonPoint(
            month: mk,
            weekOfMonth: safeWeek,
            value: 0.0,
            average: 0.0,
            closing: 0.0,
            minVal: 0.0,
            maxVal: 0.0,
            recordedDays: 0,
          ),
        );
        continue;
      }

      final values = bucket
          .map((s) => extractMetric(s, metric, accountId: accountId))
          .toList();
      final sum = values.fold<double>(0.0, (acc, v) => acc + v);
      final avg = sum / values.length;
      final closing = values.last;
      final minVal = values.reduce(math.min);
      final maxVal = values.reduce(math.max);

      final selectedValue = switch (aggregation) {
        WeekAggregation.average => avg,
        WeekAggregation.closing => closing,
        WeekAggregation.max => maxVal,
        WeekAggregation.min => minVal,
      };

      double? delta;
      double? deltaPct;
      if (prevValidValue != null) {
        delta = selectedValue - prevValidValue;
        if (prevValidValue.abs() > 0.0001) {
          deltaPct = (delta / prevValidValue.abs()) * 100.0;
        }
      }
      prevValidValue = selectedValue;

      results.add(
        WeekMonthComparisonPoint(
          month: mk,
          weekOfMonth: safeWeek,
          value: selectedValue,
          average: avg,
          closing: closing,
          minVal: minVal,
          maxVal: maxVal,
          recordedDays: bucket.length,
          deltaFromPrevMonth: delta,
          deltaPercent: deltaPct,
        ),
      );
    }

    return results;
  }

  /// Summarizes the active series (change, peak, trough, average, recording streak).
  static BalancePeriodInsights computeInsights(
    List<BalancePoint> series,
    List<DailyBalanceSnapshot> allSnapshots, {
    DateTime? now,
  }) {
    final streak = _computeStreak(allSnapshots, now: now ?? DateTime.now());
    if (series.isEmpty) {
      return BalancePeriodInsights(
        recordedDays: 0,
        latestValue: 0.0,
        periodChange: 0.0,
        periodChangePercent: null,
        maxValue: 0.0,
        minValue: 0.0,
        averageValue: 0.0,
        currentStreakDays: streak,
      );
    }

    final first = series.first;
    final last = series.last;
    final change = last.primaryValue - first.primaryValue;
    final changePct = first.primaryValue.abs() > 0.0001
        ? (change / first.primaryValue.abs()) * 100.0
        : null;

    var maxPoint = series.first;
    var minPoint = series.first;
    var sum = 0.0;
    for (final p in series) {
      sum += p.primaryValue;
      if (p.primaryValue > maxPoint.primaryValue) maxPoint = p;
      if (p.primaryValue < minPoint.primaryValue) minPoint = p;
    }

    return BalancePeriodInsights(
      recordedDays: series.length,
      latestValue: last.primaryValue,
      periodChange: change,
      periodChangePercent: changePct,
      maxValue: maxPoint.primaryValue,
      maxDate: maxPoint.date,
      minValue: minPoint.primaryValue,
      minDate: minPoint.date,
      averageValue: sum / series.length,
      currentStreakDays: streak,
    );
  }

  static int _computeStreak(
    List<DailyBalanceSnapshot> allSnapshots, {
    required DateTime now,
  }) {
    if (allSnapshots.isEmpty) return 0;
    final keys = allSnapshots.map((s) => s.dateKey).toSet();
    final today = DateTime(now.year, now.month, now.day);
    var cursor = today;

    // Allow streak to stay alive if user hasn't logged today yet but logged yesterday.
    if (!keys.contains(DailyBalanceSnapshot.formatDateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!keys.contains(DailyBalanceSnapshot.formatDateKey(cursor))) {
        return 0;
      }
    }

    var count = 0;
    while (keys.contains(DailyBalanceSnapshot.formatDateKey(cursor))) {
      count++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    return count;
  }

  /// Builds positive asset distribution percentages plus card debt items.
  static List<AccountAllocationItem> buildAllocation(
    DailyBalanceSnapshot? snapshot,
    List<BalanceAccount> accounts,
  ) {
    if (snapshot == null) return const <AccountAllocationItem>[];

    final accountById = <int, BalanceAccount>{
      for (final a in accounts)
        if (a.id != null) a.id!: a,
    };

    double positiveTotal = 0.0;
    for (final e in snapshot.entries) {
      if (e.kindSnapshot != BalanceAccountKind.creditCard && e.amount > 0) {
        positiveTotal += e.amount;
      }
    }

    final items = <AccountAllocationItem>[];
    for (final e in snapshot.entries) {
      final acc = accountById[e.accountId];
      final isCard = e.kindSnapshot == BalanceAccountKind.creditCard;
      final debt = e.creditCardDebt;
      if (e.amount == 0 && debt == 0 && e.creditLimitSnapshot == 0) {
        continue;
      }
      final share = (!isCard && e.amount > 0 && positiveTotal > 0)
          ? (e.amount / positiveTotal) * 100.0
          : 0.0;

      items.add(
        AccountAllocationItem(
          accountId: e.accountId,
          name: acc?.name ?? e.accountNameSnapshot,
          kind: e.kindSnapshot,
          iconKey: acc?.iconKey ?? (isCard ? 'credit_card' : 'wallet'),
          colorValue: acc?.colorValue ?? (isCard ? 0xFFD97706 : 0xFF0D9488),
          amount: e.amount,
          debt: debt,
          creditLimit: e.creditLimitSnapshot,
          sharePercent: share,
        ),
      );
    }

    items.sort((a, b) {
      final aIsCard = a.kind == BalanceAccountKind.creditCard ? 1 : 0;
      final bIsCard = b.kind == BalanceAccountKind.creditCard ? 1 : 0;
      if (aIsCard != bIsCard) return aIsCard.compareTo(bIsCard);
      return b.amount.abs().compareTo(a.amount.abs());
    });
    return items;
  }

  /// Sorted unique months present in snapshots (always includes current month).
  static List<MonthKey> availableMonths(
    List<DailyBalanceSnapshot> all, {
    DateTime? now,
  }) {
    final set = <MonthKey>{
      MonthKey.fromDate(now ?? DateTime.now()),
      for (final s in all) MonthKey.fromDate(s.date),
    };
    final list = set.toList()..sort();
    return list;
  }

  /// Computes Suggestion 1 reconciliation comparing actual balance movement
  /// between [previousSnapshot] and [currentFinalNet] against logged expenses
  /// and incomes over the intervening interval.
  static ReconciliationResult computeReconciliation({
    required DailyBalanceSnapshot previousSnapshot,
    required double currentFinalNet,
    required double loggedExpenses,
    required double loggedIncomes,
  }) {
    final actualChange = currentFinalNet - previousSnapshot.finalNetTotal;
    final expectedChange = loggedIncomes - loggedExpenses;
    final discrepancy = actualChange - expectedChange;
    final ReconciliationStatus status;
    if (discrepancy.abs() <= 1.0) {
      status = ReconciliationStatus.matched;
    } else if (discrepancy < -1.0) {
      status = ReconciliationStatus.unloggedExpenses;
    } else {
      status = ReconciliationStatus.unloggedIncome;
    }
    return ReconciliationResult(
      actualBalanceChange: actualChange,
      expectedChange: expectedChange,
      loggedExpenses: loggedExpenses,
      loggedIncomes: loggedIncomes,
      discrepancy: discrepancy,
      status: status,
    );
  }

  /// Returns the next calendar occurrence of [dayOfMonth] (1..31) on or after [anchor],
  /// clamped cleanly to shorter months like February.
  static DateTime nextOccurrenceOfDay(int dayOfMonth, DateTime anchor) {
    final safeDay = dayOfMonth.clamp(1, 31);
    final base = DateTime(anchor.year, anchor.month, anchor.day);

    int clampedDayFor(int year, int month) {
      final maxD = DatePeriodCalculator.daysInMonth(year, month);
      return safeDay > maxD ? maxD : safeDay;
    }

    final thisMonthCandidate =
        DateTime(base.year, base.month, clampedDayFor(base.year, base.month));
    if (!thisMonthCandidate.isBefore(base)) return thisMonthCandidate;

    final nextMonthDate = DateTime(base.year, base.month + 1, 1);
    return DateTime(
      nextMonthDate.year,
      nextMonthDate.month,
      clampedDayFor(nextMonthDate.year, nextMonthDate.month),
    );
  }

  /// Computes Suggestion 3 upcoming due dates (credit cards / gam'iya / installments)
  /// and projected remaining liquidity after upcoming dues within 30 days.
  static ObligationsForecast computeUpcomingObligations(
    List<BalanceAccount> accounts,
    DailyBalanceSnapshot? latestSnapshot, {
    Map<int, double>? liveAmountsByAccountId,
    Map<int, double>? liveLimitsByAccountId,
    DateTime? now,
  }) {
    final todayRef = now ?? DateTime.now();
    final today = DateTime(todayRef.year, todayRef.month, todayRef.day);

    double currentLiquidity = 0.0;
    if (liveAmountsByAccountId != null) {
      for (final acc in accounts.where((a) => !a.isArchived && !a.isCreditCard)) {
        final id = acc.id;
        if (id != null) currentLiquidity += liveAmountsByAccountId[id] ?? 0.0;
      }
    } else if (latestSnapshot != null) {
      currentLiquidity = latestSnapshot.totalWithoutCreditCard;
    }

    final items = <UpcomingObligation>[];
    for (final acc in accounts.where((a) => !a.isArchived && a.dueDay != null)) {
      final id = acc.id;
      if (id == null) continue;
      final nextDue = nextOccurrenceOfDay(acc.dueDay!, today);
      final daysUntil = nextDue.difference(today).inDays;
      final nextStatement = acc.statementDay != null
          ? nextOccurrenceOfDay(acc.statementDay!, today)
          : null;

      double amountDue;
      if (acc.isCreditCard) {
        final available = liveAmountsByAccountId != null
            ? (liveAmountsByAccountId[id] ?? 0.0)
            : (latestSnapshot?.valueForAccount(id) ?? 0.0);
        final limit = liveLimitsByAccountId != null
            ? (liveLimitsByAccountId[id] ?? acc.creditLimit)
            : (latestSnapshot?.entryForAccount(id)?.creditLimitSnapshot ??
                acc.creditLimit);
        final effLimit = limit > 0 ? limit : acc.creditLimit;
        amountDue = effLimit > 0 ? math.max(0.0, effLimit - available) : 0.0;
      } else {
        amountDue = acc.monthlyInstallment > 0 ? acc.monthlyInstallment : 0.0;
      }

      items.add(
        UpcomingObligation(
          accountId: id,
          accountName: acc.name,
          isCreditCard: acc.isCreditCard,
          nextDueDate: nextDue,
          nextStatementDate: nextStatement,
          daysUntilDue: daysUntil,
          amountDue: amountDue,
          isUrgent: daysUntil <= 5 && amountDue > 0,
        ),
      );
    }

    items.sort((a, b) => a.daysUntilDue.compareTo(b.daysUntilDue));
    final totalDueSoon = items
        .where((i) => i.daysUntilDue <= 30)
        .fold<double>(0.0, (sum, i) => sum + i.amountDue);

    return ObligationsForecast(
      obligations: items,
      totalDueSoon: totalDueSoon,
      currentLiquidity: currentLiquidity,
      projectedLiquidityAfterDues: currentLiquidity - totalDueSoon,
    );
  }

  /// Computes Suggestion 4 savings goal progress and required monthly saving.
  static GoalProgress computeGoalProgress({
    required double currentAmount,
    required double targetAmount,
    DateTime? targetDate,
    DateTime? now,
  }) {
    final safeTarget = targetAmount < 0 ? 0.0 : targetAmount;
    final remaining = math.max(0.0, safeTarget - currentAmount);
    final pct = safeTarget <= 0
        ? 0.0
        : ((currentAmount / safeTarget) * 100.0).clamp(0.0, 999.0);

    int? monthsRemaining;
    double? requiredMonthly;
    if (targetDate != null && safeTarget > 0) {
      final ref = now ?? DateTime.now();
      final diffDays = DateTime(targetDate.year, targetDate.month, targetDate.day)
          .difference(DateTime(ref.year, ref.month, ref.day))
          .inDays;
      final months = math.max(1, (diffDays / 30.0).ceil());
      monthsRemaining = diffDays <= 0 ? 0 : months;
      requiredMonthly = remaining <= 0 ? 0.0 : remaining / months;
    }

    return GoalProgress(
      currentAmount: currentAmount,
      targetAmount: safeTarget,
      remainingAmount: remaining,
      progressPercent: pct,
      monthsRemaining: monthsRemaining,
      requiredMonthlySaving: requiredMonthly,
    );
  }

  /// Computes Suggestion 4 profit/loss and ROI % for investments like Thndr.
  static InvestmentReturn computeInvestmentReturn({
    required double currentValue,
    required double investedCapital,
  }) {
    final profit = currentValue - investedCapital;
    final pct = investedCapital <= 0 ? 0.0 : (profit / investedCapital) * 100.0;
    return InvestmentReturn(
      currentValue: currentValue,
      investedCapital: investedCapital,
      profitOrLoss: profit,
      returnPercent: pct,
    );
  }
}

enum ReconciliationStatus { matched, unloggedExpenses, unloggedIncome }

class ReconciliationResult {
  const ReconciliationResult({
    required this.actualBalanceChange,
    required this.expectedChange,
    required this.loggedExpenses,
    required this.loggedIncomes,
    required this.discrepancy,
    required this.status,
  });

  final double actualBalanceChange;
  final double expectedChange;
  final double loggedExpenses;
  final double loggedIncomes;
  final double discrepancy;
  final ReconciliationStatus status;

  double get missingExpenseAmount =>
      status == ReconciliationStatus.unloggedExpenses ? -discrepancy : 0.0;

  double get extraIncomeAmount =>
      status == ReconciliationStatus.unloggedIncome ? discrepancy : 0.0;
}

class UpcomingObligation {
  const UpcomingObligation({
    required this.accountId,
    required this.accountName,
    required this.isCreditCard,
    required this.nextDueDate,
    this.nextStatementDate,
    required this.daysUntilDue,
    required this.amountDue,
    required this.isUrgent,
  });

  final int accountId;
  final String accountName;
  final bool isCreditCard;
  final DateTime nextDueDate;
  final DateTime? nextStatementDate;
  final int daysUntilDue;
  final double amountDue;
  final bool isUrgent;
}

class ObligationsForecast {
  const ObligationsForecast({
    required this.obligations,
    required this.totalDueSoon,
    required this.currentLiquidity,
    required this.projectedLiquidityAfterDues,
  });

  final List<UpcomingObligation> obligations;
  final double totalDueSoon;
  final double currentLiquidity;
  final double projectedLiquidityAfterDues;
}

class GoalProgress {
  const GoalProgress({
    required this.currentAmount,
    required this.targetAmount,
    required this.remainingAmount,
    required this.progressPercent,
    this.monthsRemaining,
    this.requiredMonthlySaving,
  });

  final double currentAmount;
  final double targetAmount;
  final double remainingAmount;
  final double progressPercent;
  final int? monthsRemaining;
  final double? requiredMonthlySaving;
}

class InvestmentReturn {
  const InvestmentReturn({
    required this.currentValue,
    required this.investedCapital,
    required this.profitOrLoss,
    required this.returnPercent,
  });

  final double currentValue;
  final double investedCapital;
  final double profitOrLoss;
  final double returnPercent;

  bool get isProfit => profitOrLoss >= 0;
}
