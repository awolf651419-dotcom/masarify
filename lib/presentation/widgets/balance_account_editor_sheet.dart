import 'package:masarify/core/constants/asset_units.dart';
import 'package:masarify/core/constants/category_presets.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:material_ui/material_ui.dart';

typedef BalanceAccountEditorResult = ({
  String name,
  BalanceAccountKind kind,
  String iconKey,
  int colorValue,
  double creditLimit,
  bool autoSyncFamilyAllowance,
  int? statementDay,
  int? dueDay,
  double monthlyInstallment,
  double targetAmount,
  DateTime? targetDate,
  double investedCapital,
  String unitCode,
  double unitRate,
});

/// Bottom sheet for adding or editing a configurable daily balance account.
class BalanceAccountEditorSheet extends StatefulWidget {
  const BalanceAccountEditorSheet({super.key, this.existing});

  final BalanceAccount? existing;

  static Future<BalanceAccountEditorResult?> show(
    BuildContext context, {
    BalanceAccount? existing,
  }) {
    return showModalBottomSheet<BalanceAccountEditorResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BalanceAccountEditorSheet(existing: existing),
    );
  }

  @override
  State<BalanceAccountEditorSheet> createState() =>
      _BalanceAccountEditorSheetState();
}

class _BalanceAccountEditorSheetState extends State<BalanceAccountEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _limitController;
  late final TextEditingController _statementDayController;
  late final TextEditingController _dueDayController;
  late final TextEditingController _installmentController;
  late final TextEditingController _targetAmountController;
  late final TextEditingController _investedCapitalController;
  late final TextEditingController _unitRateController;
  late BalanceAccountKind _kind;
  late String _iconKey;
  late int _colorValue;
  late bool _autoSyncFamilyAllowance;
  late String _unitCode;
  DateTime? _targetDate;
  String? _errorText;

  String _formatInitialNumber(double value) {
    if (value <= 0) return '';
    return value.toStringAsFixed(value == value.truncateToDouble() ? 0 : 2);
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _limitController =
        TextEditingController(text: _formatInitialNumber(e?.creditLimit ?? 0));
    _statementDayController =
        TextEditingController(text: e?.statementDay?.toString() ?? '');
    _dueDayController =
        TextEditingController(text: e?.dueDay?.toString() ?? '');
    _installmentController = TextEditingController(
      text: _formatInitialNumber(e?.monthlyInstallment ?? 0),
    );
    _targetAmountController = TextEditingController(
      text: _formatInitialNumber(e?.targetAmount ?? 0),
    );
    _investedCapitalController = TextEditingController(
      text: _formatInitialNumber(e?.investedCapital ?? 0),
    );
    _unitCode = e?.unitCode ?? AssetUnits.baseCode;
    final initialRate = e?.unitRate ?? 1.0;
    _unitRateController = TextEditingController(
      text: (AssetUnits.isForeignOrGold(_unitCode) && initialRate != 1.0)
          ? _formatInitialNumber(initialRate)
          : '',
    );
    _kind = e?.kind ?? BalanceAccountKind.asset;
    _iconKey = e?.iconKey ?? 'bank';
    _colorValue = e?.colorValue ?? CategoryPresets.colorCatalog.first;
    _autoSyncFamilyAllowance = e?.autoSyncFamilyAllowance ?? false;
    _targetDate = e?.targetDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _limitController.dispose();
    _statementDayController.dispose();
    _dueDayController.dispose();
    _installmentController.dispose();
    _targetAmountController.dispose();
    _investedCapitalController.dispose();
    _unitRateController.dispose();
    super.dispose();
  }

  double _parsePositiveDouble(String raw) {
    final normalized = ArabicNormalizer.normalizeDigits(raw.trim())
        .replaceAll(',', '')
        .replaceAll('٫', '.');
    final val = double.tryParse(normalized) ?? 0.0;
    return val > 0 ? val : 0.0;
  }

  int? _parseDay(String raw) {
    final normalized = ArabicNormalizer.normalizeDigits(raw.trim());
    final parsed = int.tryParse(normalized);
    if (parsed == null || parsed <= 0) return null;
    return parsed.clamp(1, 31);
  }

  Future<void> _pickTargetDate() async {
    final now = DateTime.now();
    final initial = _targetDate != null && _targetDate!.isAfter(now)
        ? _targetDate!
        : DateTime(now.year, now.month + 6, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 25),
      helpText: 'اختر تاريخ الهدف الادخاري',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
    );
    if (picked != null && mounted) {
      setState(() => _targetDate = DateTime(picked.year, picked.month, picked.day));
    }
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'اكتب اسم قسم الرصيد');
      return;
    }
    final isCard = _kind == BalanceAccountKind.creditCard;
    final limit = _parsePositiveDouble(_limitController.text);
    final statementDay = isCard ? _parseDay(_statementDayController.text) : null;
    final dueDay = _parseDay(_dueDayController.text);
    final installment =
        isCard ? 0.0 : _parsePositiveDouble(_installmentController.text);
    final targetAmount =
        isCard ? 0.0 : _parsePositiveDouble(_targetAmountController.text);
    final investedCapital =
        isCard ? 0.0 : _parsePositiveDouble(_investedCapitalController.text);
    final effectiveUnitCode = isCard ? AssetUnits.baseCode : _unitCode;
    final parsedRate = _parsePositiveDouble(_unitRateController.text);
    final effectiveRate =
        (!isCard && AssetUnits.isForeignOrGold(effectiveUnitCode) && parsedRate > 0)
            ? parsedRate
            : 1.0;

    Navigator.of(context).pop((
      name: name,
      kind: _kind,
      iconKey: _iconKey,
      colorValue: _colorValue,
      creditLimit: isCard ? limit : 0.0,
      autoSyncFamilyAllowance: isCard ? false : _autoSyncFamilyAllowance,
      statementDay: statementDay,
      dueDay: dueDay,
      monthlyInstallment: installment,
      targetAmount: targetAmount,
      targetDate: isCard || targetAmount <= 0 ? null : _targetDate,
      investedCapital: investedCapital,
      unitCode: effectiveUnitCode,
      unitRate: effectiveRate,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final viewInsets = MediaQuery.of(context).viewInsets;
    final isCard = _kind == BalanceAccountKind.creditCard;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.existing == null
                  ? 'إضافة قسم رصيد جديد'
                  : 'تعديل قسم الرصيد',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('balance_account_name_field'),
              controller: _nameController,
              autofocus: widget.existing == null,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                labelText: 'اسم الحساب أو القسم',
                hintText: 'مثال: حساب بنك مصر / ذهب / محفظة إلكترونية',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'نوع الحساب',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<BalanceAccountKind>(
              segments: BalanceAccountKind.values
                  .map(
                    (k) => ButtonSegment<BalanceAccountKind>(
                      value: k,
                      label: Text(
                        k.labelAr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              selected: <BalanceAccountKind>{_kind},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) setState(() => _kind = sel.first);
              },
            ),
            if (isCard) ...<Widget>[
              const SizedBox(height: 12),
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  key: const Key('balance_account_limit_field'),
                  controller: _limitController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'حد فيزا المشتريات الإجمالي',
                    hintText: '50000',
                  ),
                ),
              ),
            ] else ...<Widget>[
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('balance_account_auto_sync_switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'سحب المتبقي تلقائياً من شاشة الأسرة',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: const Text(
                  'يربط الحساب بمجموع المتبقي من مصروف الزوجة والأولاد',
                ),
                value: _autoSyncFamilyAllowance,
                onChanged: (v) => setState(() => _autoSyncFamilyAllowance = v),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              'مواعيد السداد والأقساط (اختياري)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (isCard)
              Row(
                children: <Widget>[
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        key: const Key('balance_account_statement_day_field'),
                        controller: _statementDayController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'يوم كشف الحساب (1-31)',
                          hintText: '20',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        key: const Key('balance_account_due_day_field'),
                        controller: _dueDayController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'يوم السداد (1-31)',
                          hintText: '10',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: <Widget>[
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        key: const Key('balance_account_due_day_field'),
                        controller: _dueDayController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'يوم القسط / السداد',
                          hintText: '1-31',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        key: const Key('balance_account_installment_field'),
                        controller: _installmentController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'القسط الشهري',
                          hintText: '2000',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            if (!isCard) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'الأهداف الادخارية وعوائد الاستثمار (اختياري)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  key: const Key('balance_account_target_amount_field'),
                  controller: _targetAmountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'الهدف الادخاري المطلوب',
                    hintText: 'مثال: 100000 للحصالة أو شقة العاشر',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('balance_account_target_date_button'),
                      onPressed: _pickTargetDate,
                      icon: const Icon(Icons.event_rounded, size: 18),
                      label: Text(
                        _targetDate != null
                            ? 'تاريخ الهدف: ${DatePeriodCalculator.formatShortDate(_targetDate!)}'
                            : 'تحديد تاريخ الهدف (اختياري)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_targetDate != null)
                    IconButton(
                      tooltip: 'مسح التاريخ',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _targetDate = null),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  key: const Key('balance_account_invested_capital_field'),
                  controller: _investedCapitalController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'رأس المال المستثمر (لمتابعة الربح/ROI)',
                    hintText: 'مثال: قيمة إيداعات ثندر',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'العملة / وحدة التقييم',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: AssetUnits.all.map((u) {
                  return ChoiceChip(
                    key: Key('unit_chip_${u.code}'),
                    label: Text(u.labelAr),
                    selected: _unitCode == u.code,
                    onSelected: (_) => setState(() => _unitCode = u.code),
                  );
                }).toList(),
              ),
              if (AssetUnits.isForeignOrGold(_unitCode)) ...<Widget>[
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    key: const Key('balance_account_unit_rate_field'),
                    controller: _unitRateController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'سعر صرف مخصص اختياري (اتركه فارغاً للسعر العام)',
                      hintText: AssetUnits.byCode(_unitCode).defaultRate.toString(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 14),
            Text(
              'اللون',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CategoryPresets.colorCatalog.map((cVal) {
                final selected = cVal == _colorValue;
                return InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => setState(() => _colorValue = cVal),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(cVal),
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: colors.onSurface, width: 2.5)
                          : null,
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 16,
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              'الأيقونة',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: CategoryPresets.iconKeys.map((key) {
                final selected = key == _iconKey;
                final color = Color(_colorValue);
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _iconKey = key),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: selected
                          ? color.withValues(alpha: 0.18)
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                      border: selected
                          ? Border.all(color: color, width: 1.6)
                          : null,
                    ),
                    child: Icon(
                      CategoryPresets.iconForKey(key),
                      size: 20,
                      color: selected ? color : colors.onSurfaceVariant,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('save_balance_account_button'),
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(widget.existing == null ? 'إضافة القسم' : 'حفظ التعديلات'),
            ),
          ],
        ),
      ),
    );
  }
}
