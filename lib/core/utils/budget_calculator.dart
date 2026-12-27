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
}
