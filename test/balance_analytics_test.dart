import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/utils/balance_analytics.dart';
import 'package:masarify/data/models/balance_models.dart';

DailyBalanceSnapshot _snap({
  required DateTime date,
  required double bank,
  required double point,
  required double cardAvailable,
  required double cardLimit,
}) {
  return DailyBalanceSnapshot(
    dateKey: DailyBalanceSnapshot.formatDateKey(date),
    date: DateTime(date.year, date.month, date.day),
    createdAt: date,
    updatedAt: date,
    entries: <DailyBalanceEntry>[
      DailyBalanceEntry(
        accountId: 1,
        accountNameSnapshot: 'حساب البنك الأهلي',
        kindSnapshot: BalanceAccountKind.asset,
        amount: bank,
      ),
      DailyBalanceEntry(
        accountId: 10,
        accountNameSnapshot: 'رصيد النقطة',
        kindSnapshot: BalanceAccountKind.signedAsset,
        amount: point,
      ),
      DailyBalanceEntry(
        accountId: 11,
        accountNameSnapshot: 'فيزا المشتريات',
        kindSnapshot: BalanceAccountKind.creditCard,
        amount: cardAvailable,
        creditLimitSnapshot: cardLimit,
      ),
    ],
  );
}

void main() {
  group('DailyBalanceSnapshot & credit card debt math', () {
    test('calculates debt accurately and clamps at zero when limit is 0 or available >= limit', () {
      final normalCard = DailyBalanceEntry(
        accountId: 11,
        accountNameSnapshot: 'فيزا',
        kindSnapshot: BalanceAccountKind.creditCard,
        amount: 42000,
        creditLimitSnapshot: 50000,
      );
      expect(normalCard.creditCardDebt, 8000);
      expect(normalCard.creditUtilizationRatio, closeTo(0.16, 0.001));

      final overLimitAvailable = normalCard.copyWith(amount: 52000);
      expect(overLimitAvailable.creditCardDebt, 0);
      expect(overLimitAvailable.creditUtilizationRatio, 0);

      final zeroLimit = normalCard.copyWith(creditLimitSnapshot: 0);
      expect(zeroLimit.creditCardDebt, 0);
      expect(zeroLimit.creditUtilizationRatio, 0);
    });

    test('computes totalWithoutCreditCard with positive and negative signed assets and finalNetTotal', () {
      final positivePoint = _snap(
        date: DateTime(2026, 12, 1),
        bank: 30000,
        point: 1500,
        cardAvailable: 40000,
        cardLimit: 50000,
      );
      expect(positivePoint.totalWithoutCreditCard, 31500);
      expect(positivePoint.totalCreditCardDebt, 10000);
      expect(positivePoint.finalNetTotal, 21500);

      final negativePoint = _snap(
        date: DateTime(2026, 12, 2),
        bank: 30000,
        point: -2000,
        cardAvailable: 45000,
        cardLimit: 50000,
      );
      expect(negativePoint.totalWithoutCreditCard, 28000);
      expect(negativePoint.totalCreditCardDebt, 5000);
      expect(negativePoint.finalNetTotal, 23000);
    });
  });

  group('BalanceAnalytics filtering, series, same-week comparison & insights', () {
    final samples = <DailyBalanceSnapshot>[
      _snap(date: DateTime(2026, 9, 10), bank: 10000, point: 0, cardAvailable: 48000, cardLimit: 50000), // net 8000
      _snap(date: DateTime(2026, 10, 9), bank: 14000, point: 0, cardAvailable: 46000, cardLimit: 50000), // net 10000
      _snap(date: DateTime(2026, 10, 12), bank: 16000, point: 0, cardAvailable: 46000, cardLimit: 50000), // net 12000
      _snap(date: DateTime(2026, 11, 11), bank: 20000, point: -500, cardAvailable: 45500, cardLimit: 50000), // net 15000
      _snap(date: DateTime(2026, 12, 1), bank: 21000, point: 0, cardAvailable: 45000, cardLimit: 50000), // net 16000
      _snap(date: DateTime(2026, 12, 10), bank: 25000, point: 0, cardAvailable: 45000, cardLimit: 50000), // net 20000
      _snap(date: DateTime(2026, 12, 25), bank: 27000, point: -1000, cardAvailable: 46000, cardLimit: 50000), // net 22000
      _snap(date: DateTime(2026, 12, 26), bank: 28000, point: 0, cardAvailable: 47000, cardLimit: 50000), // net 25000
    ];

    test('filterSnapshotsByRange supports single, 3m, 6m, 12m, and custom months', () {
      const dec = MonthKey(2026, 12);
      final single = BalanceAnalytics.filterSnapshotsByRange(
        samples,
        preset: BalanceRangePreset.singleMonth,
        activeMonth: dec,
      );
      expect(single.length, 4);

      final last3 = BalanceAnalytics.filterSnapshotsByRange(
        samples,
        preset: BalanceRangePreset.last3Months,
        activeMonth: dec,
        referenceNow: DateTime(2026, 12, 1),
      );
      expect(last3.length, 7); // Oct, Nov, Dec (excludes Sep)

      final custom = BalanceAnalytics.filterSnapshotsByRange(
        samples,
        preset: BalanceRangePreset.customMonths,
        activeMonth: dec,
        customMonths: <MonthKey>{const MonthKey(2026, 9), const MonthKey(2026, 12)},
      );
      expect(custom.length, 5);
    });

    test('buildDailySeries computes deltas and dual-line secondary overlay', () {
      final dec = BalanceAnalytics.filterSnapshotsByRange(
        samples,
        preset: BalanceRangePreset.singleMonth,
        activeMonth: const MonthKey(2026, 12),
      );
      final series = BalanceAnalytics.buildDailySeries(
        dec,
        metric: BalanceChartMetric.finalNet,
        includeWithoutCardOverlay: true,
      );
      expect(series.length, 4);
      expect(series[0].deltaFromPrevious, isNull);
      expect(series[0].primaryValue, 16000);
      expect(series[0].secondaryValue, 21000); // without credit card
      expect(series[1].deltaFromPrevious, 4000);
      expect(series[3].primaryValue, 25000);
    });

    test('buildSameWeekComparison evaluates Week 2 across Sep..Dec with aggregations and MoM %', () {
      final months = const <MonthKey>[
        MonthKey(2026, 9),
        MonthKey(2026, 10),
        MonthKey(2026, 11),
        MonthKey(2026, 12),
      ];
      final avgPoints = BalanceAnalytics.buildSameWeekComparison(
        samples,
        weekOfMonth: 2, // days 8..14
        months: months,
        metric: BalanceChartMetric.finalNet,
        aggregation: WeekAggregation.average,
      );
      expect(avgPoints.length, 4);
      expect(avgPoints[0].value, 8000);
      expect(avgPoints[0].deltaFromPrevMonth, isNull);

      expect(avgPoints[1].recordedDays, 2);
      expect(avgPoints[1].average, 11000); // (10000 + 12000)/2
      expect(avgPoints[1].closing, 12000);
      expect(avgPoints[1].minVal, 10000);
      expect(avgPoints[1].maxVal, 12000);
      expect(avgPoints[1].deltaFromPrevMonth, 3000);
      expect(avgPoints[1].deltaPercent, closeTo(37.5, 0.01));

      expect(avgPoints[2].value, 15000);
      expect(avgPoints[3].value, 20000);

      final closingPoints = BalanceAnalytics.buildSameWeekComparison(
        samples,
        weekOfMonth: 2,
        months: months,
        metric: BalanceChartMetric.finalNet,
        aggregation: WeekAggregation.closing,
      );
      expect(closingPoints[1].value, 12000);

      final maxPoints = BalanceAnalytics.buildSameWeekComparison(
        samples,
        weekOfMonth: 2,
        months: months,
        metric: BalanceChartMetric.finalNet,
        aggregation: WeekAggregation.max,
      );
      expect(maxPoints[1].value, 12000);

      final minPoints = BalanceAnalytics.buildSameWeekComparison(
        samples,
        weekOfMonth: 2,
        months: months,
        metric: BalanceChartMetric.finalNet,
        aggregation: WeekAggregation.min,
      );
      expect(minPoints[1].value, 10000);
    });

    test('computeInsights calculates change, peak, trough, average, and streak', () {
      final dec = BalanceAnalytics.filterSnapshotsByRange(
        samples,
        preset: BalanceRangePreset.singleMonth,
        activeMonth: const MonthKey(2026, 12),
      );
      final series = BalanceAnalytics.buildDailySeries(
        dec,
        metric: BalanceChartMetric.finalNet,
      );
      final insights = BalanceAnalytics.computeInsights(
        series,
        samples,
        now: DateTime(2026, 12, 26),
      );
      expect(insights.recordedDays, 4);
      expect(insights.latestValue, 25000);
      expect(insights.periodChange, 9000);
      expect(insights.periodChangePercent, closeTo(56.25, 0.01));
      expect(insights.maxValue, 25000);
      expect(insights.minValue, 16000);
      expect(insights.averageValue, closeTo((16000 + 20000 + 22000 + 25000) / 4, 0.01));
      expect(insights.currentStreakDays, 2); // Dec 25 & Dec 26
    });

    test('buildAllocation calculates positive asset shares and includes credit card debt', () {
      final accounts = <BalanceAccount>[
        const BalanceAccount(
          id: 1,
          name: 'حساب البنك الأهلي',
          kind: BalanceAccountKind.asset,
          iconKey: 'bank',
          colorValue: 0xFF16A34A,
        ),
        const BalanceAccount(
          id: 10,
          name: 'رصيد النقطة',
          kind: BalanceAccountKind.signedAsset,
          iconKey: 'swap',
          colorValue: 0xFF0891B2,
        ),
        const BalanceAccount(
          id: 11,
          name: 'فيزا المشتريات',
          kind: BalanceAccountKind.creditCard,
          iconKey: 'credit_card',
          colorValue: 0xFFD97706,
          creditLimit: 50000,
        ),
      ];
      final items = BalanceAnalytics.buildAllocation(samples[6], accounts);
      expect(items.length, 3);
      final bank = items.firstWhere((i) => i.accountId == 1);
      final card = items.firstWhere((i) => i.accountId == 11);
      expect(bank.sharePercent, closeTo(100.0, 0.01));
      expect(card.debt, 4000);
    });
  });

  group('BalanceAnalytics v4 smart features (#1, #3, #4)', () {
    test('computeReconciliation detects matched, unloggedExpenses, and unloggedIncome', () {
      final prev = _snap(
        date: DateTime(2026, 12, 1),
        bank: 10000,
        point: 0,
        cardAvailable: 50000,
        cardLimit: 50000,
      ); // net = 10000

      final matched = BalanceAnalytics.computeReconciliation(
        previousSnapshot: prev,
        currentFinalNet: 11500,
        loggedExpenses: 500,
        loggedIncomes: 2000,
      );
      expect(matched.status, ReconciliationStatus.matched);
      expect(matched.missingExpenseAmount, 0);

      final missingExp = BalanceAnalytics.computeReconciliation(
        previousSnapshot: prev,
        currentFinalNet: 9200,
        loggedExpenses: 500,
        loggedIncomes: 0,
      );
      expect(missingExp.status, ReconciliationStatus.unloggedExpenses);
      expect(missingExp.missingExpenseAmount, 300);

      final extraInc = BalanceAnalytics.computeReconciliation(
        previousSnapshot: prev,
        currentFinalNet: 10800,
        loggedExpenses: 200,
        loggedIncomes: 0,
      );
      expect(extraInc.status, ReconciliationStatus.unloggedIncome);
      expect(extraInc.extraIncomeAmount, 1000);
    });

    test('nextOccurrenceOfDay clamps February end cleanly', () {
      expect(
        BalanceAnalytics.nextOccurrenceOfDay(31, DateTime(2026, 2, 10)),
        DateTime(2026, 2, 28),
      );
      expect(
        BalanceAnalytics.nextOccurrenceOfDay(15, DateTime(2026, 12, 20)),
        DateTime(2027, 1, 15),
      );
      expect(
        BalanceAnalytics.nextOccurrenceOfDay(20, DateTime(2026, 12, 20)),
        DateTime(2026, 12, 20),
      );
    });

    test('computeUpcomingObligations sorts dues, flags urgent, and computes projected liquidity', () {
      final accounts = <BalanceAccount>[
        const BalanceAccount(
          id: 1,
          name: 'بنك الأهلي',
          kind: BalanceAccountKind.asset,
          iconKey: 'bank',
          colorValue: 0xFF16A34A,
        ),
        const BalanceAccount(
          id: 6,
          name: 'رصيد جمعية',
          kind: BalanceAccountKind.asset,
          iconKey: 'savings',
          colorValue: 0xFF0D9488,
          dueDay: 15,
          monthlyInstallment: 2000,
        ),
        const BalanceAccount(
          id: 11,
          name: 'فيزا المشتريات',
          kind: BalanceAccountKind.creditCard,
          iconKey: 'credit_card',
          colorValue: 0xFFD97706,
          creditLimit: 50000,
          statementDay: 25,
          dueDay: 12,
        ),
      ];
      final snap = DailyBalanceSnapshot(
        dateKey: '2026-12-10',
        date: DateTime(2026, 12, 10),
        createdAt: DateTime(2026, 12, 10),
        updatedAt: DateTime(2026, 12, 10),
        entries: const <DailyBalanceEntry>[
          DailyBalanceEntry(
            accountId: 1,
            accountNameSnapshot: 'بنك الأهلي',
            kindSnapshot: BalanceAccountKind.asset,
            amount: 15000,
          ),
          DailyBalanceEntry(
            accountId: 11,
            accountNameSnapshot: 'فيزا المشتريات',
            kindSnapshot: BalanceAccountKind.creditCard,
            amount: 46000,
            creditLimitSnapshot: 50000,
          ),
        ],
      );

      final forecast = BalanceAnalytics.computeUpcomingObligations(
        accounts,
        snap,
        now: DateTime(2026, 12, 10),
      );
      expect(forecast.obligations.length, 2);
      expect(forecast.obligations[0].accountName, 'فيزا المشتريات');
      expect(forecast.obligations[0].daysUntilDue, 2);
      expect(forecast.obligations[0].amountDue, 4000);
      expect(forecast.obligations[0].isUrgent, isTrue);

      expect(forecast.obligations[1].accountName, 'رصيد جمعية');
      expect(forecast.obligations[1].daysUntilDue, 5);
      expect(forecast.obligations[1].amountDue, 2000);

      expect(forecast.totalDueSoon, 6000);
      expect(forecast.currentLiquidity, 15000);
      expect(forecast.projectedLiquidityAfterDues, 9000);
    });

    test('computeGoalProgress and computeInvestmentReturn calculate accurately', () {
      final goal = BalanceAnalytics.computeGoalProgress(
        currentAmount: 40000,
        targetAmount: 100000,
        targetDate: DateTime(2027, 6, 1),
        now: DateTime(2026, 12, 1),
      );
      expect(goal.progressPercent, closeTo(40.0, 0.01));
      expect(goal.remainingAmount, 60000);
      expect(goal.monthsRemaining, isNotNull);
      expect(goal.requiredMonthlySaving, greaterThan(0));

      final profit = BalanceAnalytics.computeInvestmentReturn(
        currentValue: 12000,
        investedCapital: 10000,
      );
      expect(profit.isProfit, isTrue);
      expect(profit.profitOrLoss, 2000);
      expect(profit.returnPercent, closeTo(20.0, 0.01));

      final loss = BalanceAnalytics.computeInvestmentReturn(
        currentValue: 9000,
        investedCapital: 10000,
      );
      expect(loss.isProfit, isFalse);
      expect(loss.profitOrLoss, -1000);
      expect(loss.returnPercent, closeTo(-10.0, 0.01));
    });
  });
}

