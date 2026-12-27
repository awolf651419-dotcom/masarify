import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:provider/provider.dart';

/// Shared period selector (`يومي | أسبوعي | شهري | سنوي`) and date navigator.
class PeriodHeader extends StatelessWidget {
  const PeriodHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final expensesProvider = context.watch<ExpensesProvider>();
    final settings = context.watch<SettingsProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final hasCustomRange = expensesProvider.filter.hasCustomDateRange;
    final rangeLabel = hasCustomRange
        ? _formatCustomRange(
            expensesProvider.filter.customStartDate,
            expensesProvider.filter.customEndDate,
          )
        : DatePeriodCalculator.formatPeriodLabel(
            expensesProvider.currentRange,
            monthStartDay: settings.monthStartDay,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Segmented selector row
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            children: PeriodType.values.map((period) {
              final selected =
                  !hasCustomRange && expensesProvider.periodType == period;
              return Expanded(
                child: Material(
                  color: selected ? colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => expensesProvider.setPeriodType(period),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(
                        period.labelAr,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),
        // Date navigator row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.8),
            ),
          ),
          child: Row(
            children: <Widget>[
              IconButton(
                key: const Key('period_prev_button'),
                tooltip: 'الفترة السابقة',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => expensesProvider.goToPreviousPeriod(),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      rangeLabel,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (hasCustomRange ||
                        (expensesProvider.periodType == PeriodType.monthly &&
                            settings.monthStartDay > 1))
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          hasCustomRange
                              ? 'نطاق مخصص من الفلاتر'
                              : 'يبدأ الشهر يوم ${settings.monthStartDay}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (!expensesProvider.isCurrentPeriod || hasCustomRange)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: ActionChip(
                    key: const Key('period_today_chip'),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    label: const Text('الحالي'),
                    labelStyle: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                    side: BorderSide(
                      color: colors.primary.withValues(alpha: 0.4),
                    ),
                    onPressed: () => expensesProvider.goToCurrentPeriod(),
                  ),
                ),
              IconButton(
                key: const Key('period_next_button'),
                tooltip: 'الفترة التالية',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => expensesProvider.goToNextPeriod(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatCustomRange(DateTime? start, DateTime? end) {
    if (start != null && end != null) {
      return '${DatePeriodCalculator.formatShortDate(start, includeYear: false)} – ${DatePeriodCalculator.formatShortDate(end)}';
    }
    if (start != null) {
      return 'من ${DatePeriodCalculator.formatShortDate(start)}';
    }
    if (end != null) {
      return 'حتى ${DatePeriodCalculator.formatShortDate(end)}';
    }
    return 'نطاق مخصص';
  }
}
