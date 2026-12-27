import 'package:masarify/core/constants/category_presets.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:material_ui/material_ui.dart';

typedef BalanceAccountEditorResult = ({
  String name,
  BalanceAccountKind kind,
  String iconKey,
  int colorValue,
  double creditLimit,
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
  late BalanceAccountKind _kind;
  late String _iconKey;
  late int _colorValue;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _limitController = TextEditingController(
      text: (e != null && e.creditLimit > 0)
          ? e.creditLimit.toStringAsFixed(
              e.creditLimit == e.creditLimit.truncateToDouble() ? 0 : 2,
            )
          : '',
    );
    _kind = e?.kind ?? BalanceAccountKind.asset;
    _iconKey = e?.iconKey ?? 'bank';
    _colorValue = e?.colorValue ?? CategoryPresets.colorCatalog.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'اكتب اسم قسم الرصيد');
      return;
    }
    final limitRaw = ArabicNormalizer.normalizeDigits(_limitController.text.trim());
    final limit = double.tryParse(limitRaw) ?? 0.0;
    Navigator.of(context).pop((
      name: name,
      kind: _kind,
      iconKey: _iconKey,
      colorValue: _colorValue,
      creditLimit: _kind == BalanceAccountKind.creditCard && limit > 0
          ? limit
          : 0.0,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
            if (_kind == BalanceAccountKind.creditCard) ...<Widget>[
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
