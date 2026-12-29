import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';

/// Spending comparison for a single category between current and previous period.
class CategoryComparisonItem {
  const CategoryComparisonItem({
    required this.category,
    required this.currentTotal,
    required this.previousTotal,
    required this.deltaAmount,
    this.deltaPercent,
  });

  final CategoryModel category;
  final double currentTotal;
  final double previousTotal;
  final double deltaAmount;
  final double? deltaPercent;

  bool get isIncrease => deltaAmount > 0.005;
  bool get isDecrease => deltaAmount < -0.005;
}

/// Complete comparison and end-of-period forecast between two periods.
class PeriodComparisonResult {
  const PeriodComparisonResult({
    required this.currentRange,
    required this.previousRange,
    required this.currentPeriodLabel,
    required this.previousPeriodLabel,
    required this.currentTotal,
    required this.previousTotal,
    required this.deltaAmount,
    this.deltaPercent,
    required this.currentCount,
    required this.previousCount,
    required this.currentDailyAvg,
    required this.previousDailyAvg,
    required this.categoryDeltas,
    this.topIncreasedCategory,
    this.topDecreasedCategory,
    this.projectedPeriodTotal,
    this.upcomingRecurringTotal = 0.0,
    this.remainingDays = 0,
    this.projectedRemainingBudget,
  });

  final DatePeriodRange currentRange;
  final DatePeriodRange previousRange;
  final String currentPeriodLabel;
  final String previousPeriodLabel;
  final double currentTotal;
  final double previousTotal;
  final double deltaAmount;
  final double? deltaPercent;
  final int currentCount;
  final int previousCount;
  final double currentDailyAvg;
  final double previousDailyAvg;
  final List<CategoryComparisonItem> categoryDeltas;
  final CategoryComparisonItem? topIncreasedCategory;
  final CategoryComparisonItem? topDecreasedCategory;
  final double? projectedPeriodTotal;
  final double upcomingRecurringTotal;
  final int remainingDays;
  final double? projectedRemainingBudget;
}

/// Pure-Dart analytics engine comparing the active period against the previous
/// period and projecting end-of-period totals using pace + upcoming recurring bills.
class ExpenseReportAnalytics {
  ExpenseReportAnalytics._();

  static PeriodComparisonResult compare({
    required List<ExpenseModel> currentExpenses,
    required List<ExpenseModel> previousExpenses,
    required DatePeriodRange currentRange,
    required DatePeriodRange previousRange,
    required Map<int, CategoryModel> categoriesById,
    int monthStartDay = 1,
    double totalIncome = 0.0,
    List<RecurringExpenseModel> recurringRules =
        const <RecurringExpenseModel>[],
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final isCurrentPeriod = currentRange.contains(effectiveNow);

    final currentTotal =
        currentExpenses.fold<double>(0.0, (sum, e) => sum + e.amount);
    final previousTotal =
        previousExpenses.fold<double>(0.0, (sum, e) => sum + e.amount);
    final deltaAmount = currentTotal - previousTotal;
    final deltaPercent =
        previousTotal > 0 ? (deltaAmount / previousTotal) * 100.0 : null;

    final startUtc = DateTime.utc(
      currentRange.start.year,
      currentRange.start.month,
      currentRange.start.day,
    );
    final todayUtc = DateTime.utc(
      effectiveNow.year,
      effectiveNow.month,
      effectiveNow.day,
    );
    final totalDays = currentRange.dayCount < 1 ? 1 : currentRange.dayCount;
    final elapsedDays = isCurrentPeriod
        ? (todayUtc.difference(startUtc).inDays + 1).clamp(1, totalDays)
        : totalDays;
    final remainingDays = isCurrentPeriod ? (totalDays - elapsedDays) : 0;

    final prevDays = previousRange.dayCount < 1 ? 1 : previousRange.dayCount;
    final currentDailyAvg = currentTotal / elapsedDays;
    final previousDailyAvg = previousTotal / prevDays;

    // Per-category delta map.
    final currentByCat = <int, double>{};
    for (final e in currentExpenses) {
      currentByCat[e.categoryId] = (currentByCat[e.categoryId] ?? 0.0) + e.amount;
    }
    final prevByCat = <int, double>{};
    for (final e in previousExpenses) {
      prevByCat[e.categoryId] = (prevByCat[e.categoryId] ?? 0.0) + e.amount;
    }
    final allCatIds = <int>{...currentByCat.keys, ...prevByCat.keys};
    final deltas = <CategoryComparisonItem>[];
    for (final id in allCatIds) {
      final curr = currentByCat[id] ?? 0.0;
      final prev = prevByCat[id] ?? 0.0;
      final diff = curr - prev;
      final pct = prev > 0 ? (diff / prev) * 100.0 : null;
      final cat = categoriesById[id] ??
          CategoryModel(
            id: id,
            name: 'غير مصنف',
            iconKey: 'other',
            colorValue: 0xFF64748B,
          );
      deltas.add(
        CategoryComparisonItem(
          category: cat,
          currentTotal: curr,
          previousTotal: prev,
          deltaAmount: diff,
          deltaPercent: pct,
        ),
      );
    }
    deltas.sort((a, b) => b.deltaAmount.abs().compareTo(a.deltaAmount.abs()));

    CategoryComparisonItem? topIncreased;
    CategoryComparisonItem? topDecreased;
    for (final item in deltas) {
      if (item.isIncrease &&
          (topIncreased == null || item.deltaAmount > topIncreased.deltaAmount)) {
        topIncreased = item;
      }
      if (item.isDecrease &&
          (topDecreased == null || item.deltaAmount < topDecreased.deltaAmount)) {
        topDecreased = item;
      }
    }

    // Forecast end-of-period spend only while inside the active period.
    double? projectedTotal;
    double upcomingRecurring = 0.0;
    double? projectedRemainingBudget;

    if (isCurrentPeriod && remainingDays > 0) {
      final tomorrowStart = DateTime(
        effectiveNow.year,
        effectiveNow.month,
        effectiveNow.day + 1,
      );
      for (final rule in recurringRules) {
        if (!rule.isActive) continue;
        var due = rule.nextDueDate;
        var guard = 0;
        while (!due.isBefore(tomorrowStart) &&
            due.isBefore(currentRange.end) &&
            guard < 60) {
          upcomingRecurring += rule.amount;
          due = rule.advanceDate(due);
          guard++;
        }
      }
      projectedTotal =
          currentTotal + (currentDailyAvg * remainingDays) + upcomingRecurring;
      if (totalIncome > 0) {
        projectedRemainingBudget = totalIncome - projectedTotal;
      }
    }

    return PeriodComparisonResult(
      currentRange: currentRange,
      previousRange: previousRange,
      currentPeriodLabel: DatePeriodCalculator.formatPeriodLabel(
        currentRange,
        monthStartDay: monthStartDay,
      ),
      previousPeriodLabel: DatePeriodCalculator.formatPeriodLabel(
        previousRange,
        monthStartDay: monthStartDay,
      ),
      currentTotal: currentTotal,
      previousTotal: previousTotal,
      deltaAmount: deltaAmount,
      deltaPercent: deltaPercent,
      currentCount: currentExpenses.length,
      previousCount: previousExpenses.length,
      currentDailyAvg: currentDailyAvg,
      previousDailyAvg: previousDailyAvg,
      categoryDeltas: deltas,
      topIncreasedCategory: topIncreased,
      topDecreasedCategory: topDecreased,
      projectedPeriodTotal: projectedTotal,
      upcomingRecurringTotal: upcomingRecurring,
      remainingDays: remainingDays,
      projectedRemainingBudget: projectedRemainingBudget,
    );
  }
}
