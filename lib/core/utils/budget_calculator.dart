import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/period_range.dart';

/// Pace assessment comparing spending percentage against elapsed period days.
enum BudgetPaceStatus {
  noBudget('بدون ميزانية'),
  balanced('معدل صرف متوازن'),
  fast('الصرف أسرع من الأيام'),
  exceeded('تم تجاوز الرصيد الكلي');

  const BudgetPaceStatus(this.labelAr);

  final String labelAr;
}

/// Computed salary/allowance budget summary and day-by-day spending pace.
class BudgetSummary {
  const BudgetSummary({
    required this.totalIncome,
    required this.totalSpent,
    required this.remainingBalance,
    required this.spentPercentage,
    required this.totalDays,
    required this.elapsedDays,
    required this.remainingDays,
    required this.daysElapsedPercentage,
    required this.dailyAverageSpent,
    required this.dailyIdealBudget,
    required this.dailyRemainingAllowance,
    required this.paceStatus,
  });

  final double totalIncome;
  final double totalSpent;
  final double remainingBalance;
  final double spentPercentage;
  final int totalDays;
  final int elapsedDays;
  final int remainingDays;
  final double daysElapsedPercentage;
  final double dailyAverageSpent;
  final double dailyIdealBudget;
  final double dailyRemainingAllowance;
  final BudgetPaceStatus paceStatus;

  bool get hasBudget => totalIncome > 0;
  bool get isOverBudget => remainingBalance < 0;
}

/// Pure-Dart calculator for total balance, remaining salary/allowance, and
/// spending ratio relative to period days.
class BudgetCalculator {
  BudgetCalculator._();

  static BudgetSummary compute({
    required double totalIncome,
    required double totalSpent,
    required DatePeriodRange range,
    DateTime? now,
  }) {
    final safeIncome = totalIncome < 0 ? 0.0 : totalIncome;
    final safeSpent = totalSpent < 0 ? 0.0 : totalSpent;
    final remaining = safeIncome - safeSpent;
    final totalDays = range.dayCount.clamp(1, 3660);

    final reference = now ?? DateTime.now();
    final refDay = DateTime.utc(reference.year, reference.month, reference.day);
    final startUtc =
        DateTime.utc(range.start.year, range.start.month, range.start.day);
    final endUtc = DateTime.utc(range.end.year, range.end.month, range.end.day);

    int elapsedDays;
    if (refDay.isBefore(startUtc)) {
      elapsedDays = 0;
    } else if (!refDay.isBefore(endUtc)) {
      elapsedDays = totalDays;
    } else {
      elapsedDays = (refDay.difference(startUtc).inDays + 1).clamp(1, totalDays);
    }

    final remainingDays = (totalDays - elapsedDays).clamp(0, totalDays);
    final daysElapsedPercentage = (elapsedDays / totalDays) * 100.0;
    final spentPercentage =
        safeIncome <= 0 ? 0.0 : (safeSpent / safeIncome) * 100.0;

    final effectiveElapsedForAvg = elapsedDays == 0 ? 1 : elapsedDays;
    final dailyAverageSpent = safeSpent / effectiveElapsedForAvg;
    final dailyIdealBudget = safeIncome / totalDays;
    final effectiveRemainingDays = remainingDays == 0 ? 1 : remainingDays;
    final dailyRemainingAllowance =
        remaining <= 0 ? 0.0 : remaining / effectiveRemainingDays;

    final BudgetPaceStatus paceStatus;
    if (safeIncome <= 0) {
      paceStatus = BudgetPaceStatus.noBudget;
    } else if (safeSpent > safeIncome) {
      paceStatus = BudgetPaceStatus.exceeded;
    } else if (elapsedDays > 0 && spentPercentage > daysElapsedPercentage + 10.0) {
      paceStatus = BudgetPaceStatus.fast;
    } else {
      paceStatus = BudgetPaceStatus.balanced;
    }

    return BudgetSummary(
      totalIncome: safeIncome,
      totalSpent: safeSpent,
      remainingBalance: remaining,
      spentPercentage: spentPercentage,
      totalDays: totalDays,
      elapsedDays: elapsedDays,
      remainingDays: remainingDays,
      daysElapsedPercentage: daysElapsedPercentage,
      dailyAverageSpent: dailyAverageSpent,
      dailyIdealBudget: dailyIdealBudget,
      dailyRemainingAllowance: dailyRemainingAllowance,
      paceStatus: paceStatus,
    );
  }

  /// Evaluates active categories that have a positive `monthlyBudget`, returning
  /// alerts sorted by severity (`exceeded100`, `warning80`, `safe`) and then by
  /// highest spending percentage.
  static List<CategoryBudgetAlert> evaluateCategoryBudgets(
    List<CategoryModel> categories,
    Map<int, double> spentByCategoryId,
  ) {
    final alerts = <CategoryBudgetAlert>[];
    for (final cat in categories) {
      final id = cat.id;
      if (cat.isArchived || id == null || cat.monthlyBudget <= 0) continue;
      final spentRaw = spentByCategoryId[id] ?? 0.0;
      final spent = spentRaw < 0 ? 0.0 : spentRaw;
      final budget = cat.monthlyBudget;
      final remaining = budget - spent;
      final percent = (spent / budget) * 100.0;
      final CategoryBudgetStatus status;
      if (percent >= 100.0) {
        status = CategoryBudgetStatus.exceeded100;
      } else if (percent >= 80.0) {
        status = CategoryBudgetStatus.warning80;
      } else {
        status = CategoryBudgetStatus.safe;
      }
      alerts.add(
        CategoryBudgetAlert(
          category: cat,
          spent: spent,
          budget: budget,
          remaining: remaining,
          percent: percent,
          status: status,
        ),
      );
    }

    int severityRank(CategoryBudgetStatus status) => switch (status) {
          CategoryBudgetStatus.exceeded100 => 0,
          CategoryBudgetStatus.warning80 => 1,
          CategoryBudgetStatus.safe => 2,
          CategoryBudgetStatus.noBudget => 3,
        };

    alerts.sort((a, b) {
      final rankCmp =
          severityRank(a.status).compareTo(severityRank(b.status));
      if (rankCmp != 0) return rankCmp;
      return b.percent.compareTo(a.percent);
    });
    return alerts;
  }
}

/// Threshold status for an individual category's monthly spending cap.
enum CategoryBudgetStatus {
  noBudget('بدون ميزانية'),
  safe('ضمن الميزانية'),
  warning80('اقتربت من السقف'),
  exceeded100('تجاوزت السقف');

  const CategoryBudgetStatus(this.labelAr);

  final String labelAr;
}

/// Evaluated budget progress and alert info for one category.
class CategoryBudgetAlert {
  const CategoryBudgetAlert({
    required this.category,
    required this.spent,
    required this.budget,
    required this.remaining,
    required this.percent,
    required this.status,
  });

  final CategoryModel category;
  final double spent;
  final double budget;
  final double remaining;
  final double percent;
  final CategoryBudgetStatus status;
}

