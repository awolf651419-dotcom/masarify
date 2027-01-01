import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/export/expense_report_exporter.dart';
import 'package:masarify/core/export/export_platform_bridge.dart';
import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/core/utils/expense_report_analytics.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/presentation/widgets/donut_chart.dart';
import 'package:masarify/presentation/widgets/period_header.dart';
import 'package:masarify/presentation/widgets/trend_bar_chart.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/recurring_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:provider/provider.dart';

/// Reports & analytics screen with budget pace, CSV/PDF export, month-over-month
/// comparison & forecast, KPI cards, donut chart, trend bar chart, and
/// interactive category breakdown.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, required this.onCategorySelected});

  final ValueChanged<int> onCategorySelected;

  Future<void> _exportCsv(
    BuildContext context, {
    required String periodLabel,
    required String currency,
    required BudgetSummary budget,
    required PeriodComparisonResult? comparison,
  }) async {
    final expensesProvider = context.read<ExpensesProvider>();
    final categoriesById = context.read<CategoriesProvider>().byId;
    final bridge = context.read<ExportPlatformBridge>();
    final csv = ExpenseReportExporter.buildCsv(
      periodLabel: periodLabel,
      currencySymbol: currency,
      expenses: expensesProvider.expenses,
      categoriesById: categoriesById,
      breakdown: expensesProvider.categoryBreakdown,
      budget: budget,
      comparison: comparison,
    );
    final range = expensesProvider.currentRange;
    final fileName =
        'masarify_expenses_${range.start.year}_${range.start.month.toString().padLeft(2, '0')}.csv';
    final ok = await bridge.shareTextFile(
      fileName: fileName,
      mimeType: 'text/csv',
      content: csv,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'تم تجهيز تقرير المصروفات (Excel CSV) للمشاركة'
              : 'تعذر مشاركة ملف التقرير على هذا الجهاز',
        ),
      ),
    );
  }

  Future<void> _exportPdf(
    BuildContext context, {
    required String periodLabel,
    required String currency,
    required BudgetSummary budget,
    required PeriodComparisonResult? comparison,
  }) async {
    final expensesProvider = context.read<ExpensesProvider>();
    final categoriesById = context.read<CategoriesProvider>().byId;
    final bridge = context.read<ExportPlatformBridge>();
    final html = ExpenseReportExporter.buildPrintableHtml(
      periodLabel: periodLabel,
      currencySymbol: currency,
      expenses: expensesProvider.expenses,
      categoriesById: categoriesById,
      breakdown: expensesProvider.categoryBreakdown,
      budget: budget,
      comparison: comparison,
    );
    final ok = await bridge.printHtmlToPdf(
      jobName: 'تقرير المصروفات - $periodLabel',
      htmlContent: html,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'تم فتح معاينة الطباعة / حفظ PDF'
              : 'تعذر فتح نافذة الطباعة / PDF على هذا الجهاز',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expensesProvider = context.watch<ExpensesProvider>();
    final incomesProvider = context.watch<IncomesProvider>();
    final familyProvider = context.watch<FamilyProvider>();
    final categoriesProvider = context.watch<CategoriesProvider>();
    final recurringProvider = context.watch<RecurringProvider>();
    final settings = context.watch<SettingsProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currency = settings.currencySymbol;

    final breakdown = expensesProvider.categoryBreakdown;
    final trendBuckets = expensesProvider.trendBuckets;
    final highest = expensesProvider.highestExpense;
    final periodLabel = DatePeriodCalculator.formatPeriodLabel(
      expensesProvider.currentRange,
      monthStartDay: settings.monthStartDay,
    );

    final isReceivingFromFamily =
        !settings.familyRole.isFather || familyProvider.isLinkedMember;
    final receivedFromFather = isReceivingFromFamily
        ? familyProvider.totalReceivedInRange(expensesProvider.currentRange)
        : 0.0;
    final totalIncome = incomesProvider.totalIncome + receivedFromFather;
    final budget = BudgetCalculator.compute(
      totalIncome: totalIncome,
      totalSpent: expensesProvider.totalAmount,
      range: expensesProvider.currentRange,
    );

    final comparison = !expensesProvider.filter.hasCustomDateRange
        ? ExpenseReportAnalytics.compare(
            currentExpenses: expensesProvider.expenses,
            previousExpenses: expensesProvider.previousPeriodExpenses,
            currentRange: expensesProvider.currentRange,
            previousRange: expensesProvider.previousPeriodRange,
            categoriesById: categoriesProvider.byId,
            monthStartDay: settings.monthStartDay,
            totalIncome: totalIncome,
            recurringRules: recurringProvider.items,
          )
        : null;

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
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('reports_export_csv_button'),
                onPressed: () => _exportCsv(
                  context,
                  periodLabel: periodLabel,
                  currency: currency,
                  budget: budget,
                  comparison: comparison,
                ),
                icon: const Icon(Icons.table_chart_outlined, size: 18),
                label: const Text('تصدير Excel (CSV)'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('reports_export_pdf_button'),
                onPressed: () => _exportPdf(
                  context,
                  periodLabel: periodLabel,
                  currency: currency,
                  budget: budget,
                  comparison: comparison,
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('تصدير / طباعة PDF'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (comparison != null) ...<Widget>[
          _PeriodComparisonCard(
            comparison: comparison,
            currencySymbol: currency,
          ),
          const SizedBox(height: 12),
        ],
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

class _PeriodComparisonCard extends StatelessWidget {
  const _PeriodComparisonCard({
    required this.comparison,
    required this.currencySymbol,
  });

  final PeriodComparisonResult comparison;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final delta = comparison.deltaAmount;
    final isUp = delta > 0.005;
    final isDown = delta < -0.005;
    final accent = isUp
        ? colors.error
        : (isDown ? const Color(0xFF16A34A) : colors.onSurfaceVariant);

    final pctText = comparison.deltaPercent == null
        ? (comparison.currentTotal > 0 ? 'جديد' : '0%')
        : '${comparison.deltaPercent! > 0 ? "+" : ""}${comparison.deltaPercent!.toStringAsFixed(0)}%';

    return Card(
      key: const Key('reports_comparison_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'مقارنة مع الفترة السابقة',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    pctText,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'مقابل ${comparison.previousPeriodLabel}: ${CurrencyFormatter.format(comparison.previousTotal, symbol: currencySymbol)} '
              '· الفرق: ${isUp ? "+" : ""}${CurrencyFormatter.format(delta, symbol: currencySymbol)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (comparison.projectedPeriodTotal != null) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'التوقع بنهاية الفترة (${comparison.remainingDays} يوم متبقي): '
                      '${CurrencyFormatter.format(comparison.projectedPeriodTotal!, symbol: currencySymbol)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (comparison.upcomingRecurringTotal > 0 ||
                        comparison.projectedRemainingBudget != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          <String>[
                            if (comparison.upcomingRecurringTotal > 0)
                              'تشمل ${CurrencyFormatter.format(comparison.upcomingRecurringTotal, symbol: currencySymbol)} مصاريف متكررة قادمة',
                            if (comparison.projectedRemainingBudget != null)
                              comparison.projectedRemainingBudget! >= 0
                                  ? 'فائض متوقع: ${CurrencyFormatter.format(comparison.projectedRemainingBudget!, symbol: currencySymbol)}'
                                  : 'عجز متوقع: ${CurrencyFormatter.format(comparison.projectedRemainingBudget!.abs(), symbol: currencySymbol)}',
                          ].join(' · '),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (comparison.categoryDeltas.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              ...comparison.categoryDeltas.take(4).map((item) {
                final catAccent = item.isIncrease
                    ? colors.error
                    : (item.isDecrease
                        ? const Color(0xFF16A34A)
                        : colors.onSurfaceVariant);
                final catPct = item.deltaPercent == null
                    ? (item.currentTotal > 0 ? 'جديد' : '0%')
                    : '${item.deltaPercent! > 0 ? "+" : ""}${item.deltaPercent!.toStringAsFixed(0)}%';
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: <Widget>[
                      Icon(item.category.icon, size: 16, color: item.category.color),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '${item.isIncrease ? "+" : ""}${CurrencyFormatter.formatCompact(item.deltaAmount)} ($catPct)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: catAccent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
