import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/presentation/widgets/donut_chart.dart';
import 'package:masarify/presentation/widgets/period_header.dart';
import 'package:masarify/presentation/widgets/trend_bar_chart.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:provider/provider.dart';

/// Reports & analytics screen with budget pace, KPI cards, donut chart,
/// trend bar chart, and interactive category breakdown.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, required this.onCategorySelected});

  final ValueChanged<int> onCategorySelected;

  @override
  Widget build(BuildContext context) {
    final expensesProvider = context.watch<ExpensesProvider>();
    final incomesProvider = context.watch<IncomesProvider>();
    final familyProvider = context.watch<FamilyProvider>();
    final settings = context.watch<SettingsProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currency = settings.currencySymbol;

    final breakdown = expensesProvider.categoryBreakdown;
    final trendBuckets = expensesProvider.trendBuckets;
    final highest = expensesProvider.highestExpense;

    final receivedFromFather = settings.familyRole.isFather
        ? 0.0
        : familyProvider.totalReceivedInRange(expensesProvider.currentRange);
    final totalIncome = incomesProvider.totalIncome + receivedFromFather;
    final budget = BudgetCalculator.compute(
      totalIncome: totalIncome,
      totalSpent: expensesProvider.totalAmount,
      range: expensesProvider.currentRange,
    );

    final trendTitle = switch (expensesProvider.periodType) {
      PeriodType.daily => 'توزيع المصروفات خلال اليوم',
      PeriodType.weekly => 'المصروفات اليومية للأسبوع',
      PeriodType.monthly => 'المصروفات اليومية للشهر',
      PeriodType.yearly => 'المصروفات الشهرية للسنة',
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: <Widget>[
        const PeriodHeader(),
        const SizedBox(height: 12),
        if (budget.hasBudget) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'ملخص الرصيد ونسبة الصرف على الأيام',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          budget.paceStatus.labelAr,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'الرصيد الكلي: ${CurrencyFormatter.format(budget.totalIncome, symbol: currency)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'المتبقي: ${CurrencyFormatter.format(budget.remainingBalance, symbol: currency)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: budget.isOverBudget
                                ? colors.error
                                : const Color(0xFF16A34A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (budget.spentPercentage / 100.0).clamp(0.0, 1.0),
                      minHeight: 8,
                      color: budget.isOverBudget
                          ? colors.error
                          : colors.primary,
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'صُرف ${budget.spentPercentage.toStringAsFixed(0)}% مقابل ${budget.daysElapsedPercentage.toStringAsFixed(0)}% من الأيام (يوم ${budget.elapsedDays} من ${budget.totalDays}) · المتاح يومياً: ${CurrencyFormatter.format(budget.dailyRemainingAllowance, symbol: currency)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        // KPI Grid
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                label: 'الإجمالي',
                value: CurrencyFormatter.format(
                  expensesProvider.totalAmount,
                  symbol: currency,
                ),
                icon: Icons.account_balance_wallet_rounded,
                accent: colors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiCard(
                label: 'عدد العمليات',
                value: '${expensesProvider.transactionCount}',
                icon: Icons.receipt_long_rounded,
                accent: const Color(0xFF2563EB),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                label: 'المتوسط اليومي',
                value: CurrencyFormatter.format(
                  expensesProvider.averagePerDay,
                  symbol: currency,
                ),
                icon: Icons.analytics_rounded,
                accent: const Color(0xFFD97706),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiCard(
                label: 'أعلى مصروف',
                value: highest == null
                    ? '—'
                    : CurrencyFormatter.format(
                        highest.amount,
                        symbol: currency,
                      ),
                icon: Icons.arrow_upward_rounded,
                accent: const Color(0xFFDC2626),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Donut Chart Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'التوزيع حسب الأقسام',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: DonutChart(
                    items: breakdown,
                    total: expensesProvider.totalAmount,
                    currencySymbol: currency,
                  ),
                ),
                if (breakdown.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: breakdown.take(6).map((item) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: item.category.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${item.category.name} (${item.percentage.toStringAsFixed(0)}%)',
                            style: theme.textTheme.labelMedium,
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Trend Bar Chart Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  trendTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                TrendBarChart(
                  buckets: trendBuckets,
                  currencySymbol: currency,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Category Breakdown List
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'تفاصيل الأقسام',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'اضغط على أي قسم لعرض مصروفاته في الرئيسية',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (breakdown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'لا توجد مصروفات في هذه الفترة بعد',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else
                  ...breakdown.map((item) {
                    final cat = item.category;
                    final hasBudget = cat.monthlyBudget > 0;
                    final budgetRatio =
                        hasBudget ? (item.total / cat.monthlyBudget) : 0.0;
                    final isExceeded = hasBudget && budgetRatio >= 1.0;
                    final isWarning =
                        hasBudget && !isExceeded && budgetRatio >= 0.8;
                    final barColor = isExceeded
                        ? colors.error
                        : (isWarning ? const Color(0xFFD97706) : cat.color);
                    final barValue = hasBudget
                        ? budgetRatio.clamp(0.0, 1.0)
                        : (item.percentage / 100.0).clamp(0.0, 1.0);
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: cat.id == null
                          ? null
                          : () => onCategorySelected(cat.id!),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 4,
                        ),
                        child: Column(
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: cat.color.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    cat.icon,
                                    color: cat.color,
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        cat.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        '${item.count} عملية · ${item.percentage.toStringAsFixed(1)}%',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    CurrencyFormatter.format(
                                      item.total,
                                      symbol: currency,
                                    ),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (hasBudget) ...<Widget>[
                              const SizedBox(height: 5),
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      'الميزانية: ${CurrencyFormatter.format(item.total, symbol: currency)} / ${CurrencyFormatter.format(cat.monthlyBudget, symbol: currency)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: barColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: barColor.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      isExceeded
                                          ? 'تجاوز (${(budgetRatio * 100).toStringAsFixed(0)}%)'
                                          : isWarning
                                              ? 'تحذير (${(budgetRatio * 100).toStringAsFixed(0)}%)'
                                              : '${(budgetRatio * 100).toStringAsFixed(0)}%',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: barColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: barValue,
                                minHeight: 6,
                                backgroundColor:
                                    colors.surfaceContainerHighest,
                                color: barColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: accent),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
