import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/data/models/period_range.dart';

void main() {
  final juneRange = DatePeriodRange(
    type: PeriodType.monthly,
    start: DateTime(2026, 6, 1),
    end: DateTime(2026, 7, 1), // 30 days
  );

  group('BudgetCalculator', () {
    test('returns noBudget when total income is zero or negative', () {
      final zero = BudgetCalculator.compute(
        totalIncome: 0,
        totalSpent: 250,
        range: juneRange,
        now: DateTime(2026, 6, 10),
      );
      expect(zero.hasBudget, isFalse);
      expect(zero.totalIncome, 0);
      expect(zero.totalSpent, 250);
      expect(zero.remainingBalance, -250);
      expect(zero.spentPercentage, 0);
      expect(zero.elapsedDays, 10);
      expect(zero.remainingDays, 20);
      expect(zero.paceStatus, BudgetPaceStatus.noBudget);

      final negative = BudgetCalculator.compute(
        totalIncome: -100,
        totalSpent: -50,
        range: juneRange,
        now: DateTime(2026, 6, 10),
      );
      expect(negative.totalIncome, 0);
      expect(negative.totalSpent, 0);
      expect(negative.remainingBalance, 0);
      expect(negative.paceStatus, BudgetPaceStatus.noBudget);
    });

    test('computes salary + bonus + incentive + advance totals and balanced pace', () {
      const salary = 8000.0;
      const bonus = 1000.0;
      const incentive = 500.0;
      const advance = 500.0;
      const totalIncome = salary + bonus + incentive + advance; // 10000

      // Day 15 of 30 => 50% elapsed, 5000 spent => 50% spent (balanced).
      final summary = BudgetCalculator.compute(
        totalIncome: totalIncome,
        totalSpent: 5000,
        range: juneRange,
        now: DateTime(2026, 6, 15, 18, 0),
      );

      expect(summary.hasBudget, isTrue);
      expect(summary.isOverBudget, isFalse);
      expect(summary.totalIncome, 10000);
      expect(summary.totalSpent, 5000);
      expect(summary.remainingBalance, 5000);
      expect(summary.spentPercentage, closeTo(50.0, 0.001));
      expect(summary.totalDays, 30);
      expect(summary.elapsedDays, 15);
      expect(summary.remainingDays, 15);
      expect(summary.daysElapsedPercentage, closeTo(50.0, 0.001));
      expect(summary.dailyAverageSpent, closeTo(5000 / 15, 0.001));
      expect(summary.dailyIdealBudget, closeTo(10000 / 30, 0.001));
      expect(summary.dailyRemainingAllowance, closeTo(5000 / 15, 0.001));
      expect(summary.paceStatus, BudgetPaceStatus.balanced);
    });

    test('flags fast spending when spentPercentage exceeds elapsed days by > 10%', () {
      // Day 10 of 30 => 33.33% elapsed. Spending 43.3% is balanced (<= +10%).
      final borderlineBalanced = BudgetCalculator.compute(
        totalIncome: 3000,
        totalSpent: 1290, // 43.0%
        range: juneRange,
        now: DateTime(2026, 6, 10),
      );
      expect(borderlineBalanced.paceStatus, BudgetPaceStatus.balanced);

      // Spending 60% on day 10 (33.33% elapsed) => fast.
      final fast = BudgetCalculator.compute(
        totalIncome: 3000,
        totalSpent: 1800,
        range: juneRange,
        now: DateTime(2026, 6, 10),
      );
      expect(fast.spentPercentage, closeTo(60.0, 0.001));
      expect(fast.daysElapsedPercentage, closeTo(33.333, 0.01));
      expect(fast.remainingBalance, 1200);
      expect(fast.dailyRemainingAllowance, closeTo(1200 / 20, 0.001));
      expect(fast.paceStatus, BudgetPaceStatus.fast);
    });

    test('flags exceeded when spending exceeds total budget and zeroes daily allowance', () {
      final exceeded = BudgetCalculator.compute(
        totalIncome: 2000,
        totalSpent: 2450,
        range: juneRange,
        now: DateTime(2026, 6, 20),
      );
      expect(exceeded.isOverBudget, isTrue);
      expect(exceeded.remainingBalance, -450);
      expect(exceeded.spentPercentage, closeTo(122.5, 0.001));
      expect(exceeded.dailyRemainingAllowance, 0);
      expect(exceeded.paceStatus, BudgetPaceStatus.exceeded);
    });

    test('handles dates before start and on/after end of period safely', () {
      final beforeStart = BudgetCalculator.compute(
        totalIncome: 3000,
        totalSpent: 300,
        range: juneRange,
        now: DateTime(2026, 5, 31),
      );
      expect(beforeStart.elapsedDays, 0);
      expect(beforeStart.remainingDays, 30);
      expect(beforeStart.daysElapsedPercentage, 0);
      expect(beforeStart.dailyAverageSpent, 300); // guarded against /0
      expect(beforeStart.paceStatus, BudgetPaceStatus.balanced);

      final afterEnd = BudgetCalculator.compute(
        totalIncome: 3000,
        totalSpent: 1500,
        range: juneRange,
        now: DateTime(2026, 7, 1), // exclusive end
      );
      expect(afterEnd.elapsedDays, 30);
      expect(afterEnd.remainingDays, 0);
      expect(afterEnd.daysElapsedPercentage, closeTo(100.0, 0.001));
      expect(afterEnd.dailyRemainingAllowance, 1500); // guarded against /0
      expect(afterEnd.paceStatus, BudgetPaceStatus.balanced);
    });
  });
}
