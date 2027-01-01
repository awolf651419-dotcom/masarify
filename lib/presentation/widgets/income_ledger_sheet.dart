import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Bottom sheet displaying and managing salary / allowance / bonus / incentive
/// / advance entries for the active viewing period.
class IncomeLedgerSheet extends StatefulWidget {
  const IncomeLedgerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const IncomeLedgerSheet(),
    );
  }

  @override
  State<IncomeLedgerSheet> createState() => _IncomeLedgerSheetState();
}

class _IncomeLedgerSheetState extends State<IncomeLedgerSheet> {
  final _amountController = TextEditingController();
  final _titleController = TextEditingController();
  IncomeType _selectedType = IncomeType.salary;
  String? _errorText;
  bool _initializedRoleDefault = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedRoleDefault) {
      _initializedRoleDefault = true;
      final role = context.read<SettingsProvider>().familyRole;
      _selectedType = role.isFather ? IncomeType.salary : IncomeType.allowance;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _addEntry() async {
    final raw = ArabicNormalizer.normalizeDigits(_amountController.text.trim());
    final amount = double.tryParse(raw);
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'أدخل مبلغاً أكبر من صفر');
      return;
    }
    final settings = context.read<SettingsProvider>();
    await context.read<IncomesProvider>().addIncome(
          amount: amount,
          type: _selectedType,
          title: _titleController.text.trim(),
          memberName: settings.userDisplayName,
          familyId: settings.activeFamilyId.isEmpty
              ? null
              : settings.activeFamilyId,
        );
    _amountController.clear();
    _titleController.clear();
    setState(() => _errorText = null);
  }

  @override
  Widget build(BuildContext context) {
    final incomesProvider = context.watch<IncomesProvider>();
    final familyProvider = context.watch<FamilyProvider>();
    final expensesProvider = context.watch<ExpensesProvider>();
    final settings = context.watch<SettingsProvider>();
    final currency = settings.currencySymbol;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isReceivingFromFamily =
        !settings.familyRole.isFather || familyProvider.isLinkedMember;
    final isFather = !isReceivingFromFamily;
    final viewInsets = MediaQuery.of(context).viewInsets;

    final entries = incomesProvider.incomes;
    final receivedEntries = isReceivingFromFamily
        ? familyProvider.receivedIncomesInRange(expensesProvider.currentRange)
        : const [];
    final receivedTotal = isReceivingFromFamily
        ? familyProvider.totalReceivedInRange(expensesProvider.currentRange)
        : 0.0;
    final combinedTotal = incomesProvider.totalIncome + receivedTotal;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    isFather ? 'الراتب وإضافات الرصيد' : 'المصروف وإضافات الرصيد',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    CurrencyFormatter.format(
                      combinedTotal,
                      symbol: currency,
                    ),
                    key: const Key('income_ledger_total_text'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: const Color(0xFF16A34A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (isReceivingFromFamily && receivedTotal > 0) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'من الأب: ${CurrencyFormatter.format(receivedTotal, symbol: currency)} · مصادر أخرى: ${CurrencyFormatter.format(incomesProvider.totalIncome, symbol: currency)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              isFather
                  ? 'إضافة بند جديد'
                  : 'إضافة رصيد يدوي من مصادر أخرى',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: IncomeType.values.map((type) {
                final selected = _selectedType == type;
                return ChoiceChip(
                  key: Key('income_type_${type.key}'),
                  avatar: Icon(
                    type.icon,
                    size: 16,
                    color: selected ? type.color : colors.onSurfaceVariant,
                  ),
                  label: Text(type.labelAr),
                  selected: selected,
                  selectedColor: type.color.withValues(alpha: 0.16),
                  onSelected: (_) => setState(() => _selectedType = type),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: TextField(
                      key: const Key('income_amount_field'),
                      controller: _amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) {
                        if (_errorText != null) {
                          setState(() => _errorText = null);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'المبلغ ($currency)',
                        errorText: _errorText,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const Key('income_title_field'),
                    controller: _titleController,
                    decoration: InputDecoration(
                      labelText: isFather
                          ? 'البيان (اختياري)'
                          : 'المصدر / البيان (اختياري)',
                      hintText: isFather
                          ? 'مثال: مكافأة شهرية'
                          : 'مثال: هدية / مصدر آخر',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('add_income_button'),
              onPressed: _addEntry,
              icon: const Icon(Icons.add_rounded),
              label: const Text('إضافة للرصيد الكلي'),
            ),
            if (isReceivingFromFamily && receivedEntries.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                'المرسل من الأب تلقائياً (${receivedEntries.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ...receivedEntries.map((inc) {
                final type = IncomeType.fromKey(inc.typeKey);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    key: Key('father_sent_income_${inc.id}'),
                    color: const Color(0xFF16A34A).withValues(alpha: 0.06),
                    child: ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: type.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          type.icon,
                          color: type.color,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        inc.title.isNotEmpty ? inc.title : type.labelAr,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'من الأب · ${type.labelAr} · ${DatePeriodCalculator.formatShortDate(inc.date)}',
                      ),
                      trailing: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          CurrencyFormatter.format(
                            inc.amount,
                            symbol: currency,
                          ),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: const Color(0xFF16A34A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
            const SizedBox(height: 16),
            Text(
              isFather
                  ? 'البنود المسجلة في هذه الفترة (${entries.length})'
                  : 'الرصيد المسجل يدوياً / مصادر أخرى (${entries.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  isFather
                      ? 'أضف راتبك الأساسي وأي مكافأة أو سلفة أو حافز لحساب المتبقي ونسبة الصرف.'
                      : 'أي مصروف أو رصيد يرسله الأب سيظهر هنا تلقائياً، ويمكنك تسجيل أي رصيد آخر من مصادر أخرى يدوياً.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              ...entries.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: item.type.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            item.type.icon,
                            color: item.type.color,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          item.displayTitle,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${item.type.labelAr} · ${DatePeriodCalculator.formatShortDate(item.date)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                CurrencyFormatter.format(
                                  item.amount,
                                  symbol: currency,
                                ),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: const Color(0xFF16A34A),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'حذف',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: colors.error,
                                size: 20,
                              ),
                              onPressed: item.id == null
                                  ? null
                                  : () => incomesProvider.deleteIncome(item.id!),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}
