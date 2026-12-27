import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/recurring_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Screen for managing recurring expenses and subscriptions (daily, weekly,
/// monthly, yearly) with auto-log or manual confirmation support.
class RecurringExpensesScreen extends StatelessWidget {
  const RecurringExpensesScreen({super.key});

  Future<void> _openEditor(
    BuildContext context, {
    RecurringExpenseModel? existing,
  }) async {
    final result = await showModalBottomSheet<_RecurringEditorResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RecurringEditorSheet(existing: existing),
    );
    if (result == null || !context.mounted) return;
    final provider = context.read<RecurringProvider>();
    if (existing == null) {
      await provider.addRule(
        title: result.title,
        amount: result.amount,
        categoryId: result.categoryId,
        frequency: result.frequency,
        dayOfMonth: result.dayOfMonth,
        note: result.note,
        autoLog: result.autoLog,
        nextDueDate: result.nextDueDate,
      );
    } else {
      await provider.updateRule(
        existing.copyWith(
          title: result.title,
          amount: result.amount,
          categoryId: result.categoryId,
          frequency: result.frequency,
          dayOfMonth: result.dayOfMonth,
          note: result.note,
          clearNote: result.note == null || result.note!.isEmpty,
          autoLog: result.autoLog,
          nextDueDate: result.nextDueDate,
        ),
      );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    RecurringExpenseModel item,
  ) async {
    final id = item.id;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف "${item.title}"'),
        content: const Text(
          'سيتم إيقاف التكرار وحذف القاعدة. المصروفات المسجلة سابقاً ستبقى محفوظة.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<RecurringProvider>().deleteRule(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recurringProvider = context.watch<RecurringProvider>();
    final categoriesProvider = context.watch<CategoriesProvider>();
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = recurringProvider.items;

    return Scaffold(
      appBar: AppBar(
        title: const Text('المصاريف المتكررة والاشتراكات'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: theme.brightness == Brightness.dark
                    ? const <Color>[Color(0xFF0F3D3E), Color(0xFF115E59)]
                    : const <Color>[Color(0xFF0D9488), Color(0xFF0F766E)],
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'إجمالي الالتزامات الشهرية المتوقعة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: Color(0xFFCCFBF1),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      CurrencyFormatter.format(
                        recurringProvider.totalMonthlyEstimate,
                        symbol: currency,
                      ),
                      key: const Key('recurring_monthly_estimate_text'),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${recurringProvider.activeItems.length} قاعدة نشطة من أصل ${items.length}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('add_recurring_button'),
            onPressed: () => _openEditor(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('إضافة مصروف متكرر / اشتراك'),
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.repeat_rounded,
                      size: 40,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'لا توجد مصروفات متكررة بعد',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'أضف الإيجار أو اشتراك الإنترنت أو أي فاتورة ثابتة لتُسجل تلقائياً أو بتذكير شهري.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...items.map((item) {
              final cat = categoriesProvider.categoryById(item.categoryId);
              final catColor = cat?.color ?? colors.primary;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: catColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                cat?.icon ?? Icons.repeat_rounded,
                                color: catColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${cat?.name ?? "أخرى"} · ${item.frequency.labelAr}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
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
                                  item.amount,
                                  symbol: currency,
                                ),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Chip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                Icons.event_rounded,
                                size: 14,
                                color: colors.primary,
                              ),
                              label: Text(
                                'القادم: ${DatePeriodCalculator.formatShortDate(item.nextDueDate)}',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                item.autoLog
                                    ? Icons.bolt_rounded
                                    : Icons.touch_app_rounded,
                                size: 14,
                                color: item.autoLog
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFD97706),
                              ),
                              label: Text(
                                item.autoLog ? 'تسجيل تلقائي' : 'تأكيد يدوي',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Row(
                                children: <Widget>[
                                  Switch(
                                    value: item.isActive,
                                    onChanged: item.id == null
                                        ? null
                                        : (v) => recurringProvider.toggleActive(
                                              item.id!,
                                              v,
                                            ),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      item.isActive ? 'نشط' : 'موقوف',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'تعديل',
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () =>
                                  _openEditor(context, existing: item),
                            ),
                            IconButton(
                              tooltip: 'حذف',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: colors.error,
                              ),
                              onPressed: () => _confirmDelete(context, item),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

typedef _RecurringEditorResult = ({
  String title,
  double amount,
  int categoryId,
  RecurrenceFrequency frequency,
  int dayOfMonth,
  String? note,
  bool autoLog,
  DateTime nextDueDate,
});

class _RecurringEditorSheet extends StatefulWidget {
  const _RecurringEditorSheet({this.existing});

  final RecurringExpenseModel? existing;

  @override
  State<_RecurringEditorSheet> createState() => _RecurringEditorSheetState();
}

class _RecurringEditorSheetState extends State<_RecurringEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _dayController;
  late final TextEditingController _noteController;
  int? _categoryId;
  late RecurrenceFrequency _frequency;
  late bool _autoLog;
  late DateTime _nextDueDate;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final now = DateTime.now();
    _titleController = TextEditingController(text: e?.title ?? '');
    _amountController = TextEditingController(
      text: e == null
          ? ''
          : e.amount.toStringAsFixed(e.amount == e.amount.truncateToDouble() ? 0 : 2),
    );
    _dayController = TextEditingController(
      text: (e?.dayOfMonth ?? now.day).toString(),
    );
    _noteController = TextEditingController(text: e?.note ?? '');
    _frequency = e?.frequency ?? RecurrenceFrequency.monthly;
    _autoLog = e?.autoLog ?? true;
    _nextDueDate = e?.nextDueDate ?? DateTime(now.year, now.month, now.day);
    final categories = context.read<CategoriesProvider>().activeCategories;
    _categoryId = e?.categoryId ??
        (categories.isNotEmpty ? categories.first.id : null);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _dayController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ar'),
      helpText: 'تاريخ الاستحقاق القادم',
    );
    if (picked != null && mounted) {
      setState(() {
        _nextDueDate = DateTime(picked.year, picked.month, picked.day);
        if (_frequency == RecurrenceFrequency.monthly ||
            _frequency == RecurrenceFrequency.yearly) {
          _dayController.text = picked.day.toString();
        }
      });
    }
  }

  void _save() {
    final title = _titleController.text.trim();
    final rawAmt = ArabicNormalizer.normalizeDigits(_amountController.text.trim())
        .replaceAll(',', '')
        .replaceAll('٫', '.');
    final amount = double.tryParse(rawAmt);
    if (title.isEmpty) {
      setState(() => _errorText = 'اكتب اسم المصروف أو الاشتراك');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'أدخل مبلغاً أكبر من صفر');
      return;
    }
    if (_categoryId == null) {
      setState(() => _errorText = 'اختر قسماً للمصروف');
      return;
    }
    final rawDay = ArabicNormalizer.normalizeDigits(_dayController.text.trim());
    final dayOfMonth = (int.tryParse(rawDay) ?? _nextDueDate.day).clamp(1, 31);
    final note = _noteController.text.trim();

    Navigator.of(context).pop((
      title: title,
      amount: amount,
      categoryId: _categoryId!,
      frequency: _frequency,
      dayOfMonth: dayOfMonth,
      note: note.isEmpty ? null : note,
      autoLog: _autoLog,
      nextDueDate: _nextDueDate,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final categories = context.watch<CategoriesProvider>().activeCategories;
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final viewInsets = MediaQuery.of(context).viewInsets;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.existing == null
                  ? 'إضافة مصروف متكرر'
                  : 'تعديل المصروف المتكرر',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('recurring_title_field'),
              controller: _titleController,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: const InputDecoration(
                labelText: 'الاسم',
                hintText: 'مثال: إيجار، باقة الإنترنت، اشتراك جيم',
              ),
            ),
            const SizedBox(height: 10),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('recurring_amount_field'),
                controller: _amountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: InputDecoration(
                  labelText: 'المبلغ ($currency)',
                  hintText: '0',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'القسم',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: categories.map((cat) {
                final selected = _categoryId == cat.id;
                return ChoiceChip(
                  key: Key('recurring_cat_${cat.name}'),
                  avatar: Icon(cat.icon, size: 16, color: cat.color),
                  label: Text(cat.name),
                  selected: selected,
                  onSelected: (_) => setState(() => _categoryId = cat.id),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Text(
              'التكرار',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<RecurrenceFrequency>(
              showSelectedIcon: false,
              segments: RecurrenceFrequency.values
                  .map(
                    (f) => ButtonSegment<RecurrenceFrequency>(
                      value: f,
                      label: Text(
                        f.labelAr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              selected: <RecurrenceFrequency>{_frequency},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) setState(() => _frequency = sel.first);
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('recurring_due_date_button'),
                    onPressed: _pickDueDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 17),
                    label: Text(
                      'الاستحقاق: ${DatePeriodCalculator.formatShortDate(_nextDueDate)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (_frequency == RecurrenceFrequency.monthly ||
                    _frequency == RecurrenceFrequency.yearly) ...<Widget>[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 100,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        controller: _dayController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'اليوم (1-31)',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              key: const Key('recurring_autolog_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'تسجيل تلقائي عند الاستحقاق',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: const Text(
                'عند الإيقاف، سيظهر تنبيه لتأكيد التسجيل يدوياً من الرئيسية',
              ),
              value: _autoLog,
              onChanged: (v) => setState(() => _autoLog = v),
            ),
            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
              ),
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('save_recurring_button'),
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('حفظ القاعدة'),
            ),
          ],
        ),
      ),
    );
  }
}
