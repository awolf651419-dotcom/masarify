import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/constants/category_presets.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/data/models/category_model.dart';

/// Result returned from [CategoryEditorSheet].
class CategoryEditorResult {
  const CategoryEditorResult({
    required this.name,
    required this.iconKey,
    required this.colorValue,
    this.monthlyBudget = 0.0,
  });

  final String name;
  final String iconKey;
  final int colorValue;
  final double monthlyBudget;
}

/// Reusable bottom sheet for adding or editing a category with visual icon,
/// color pickers, and optional monthly budget cap.
class CategoryEditorSheet extends StatefulWidget {
  const CategoryEditorSheet({super.key, this.existing});

  final CategoryModel? existing;

  static Future<CategoryEditorResult?> show(
    BuildContext context, {
    CategoryModel? existing,
  }) {
    return showModalBottomSheet<CategoryEditorResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CategoryEditorSheet(existing: existing),
    );
  }

  @override
  State<CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends State<CategoryEditorSheet> {
  late TextEditingController _nameController;
  late TextEditingController _budgetController;
  late String _iconKey;
  late int _colorValue;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    final existingBudget = widget.existing?.monthlyBudget ?? 0.0;
    _budgetController = TextEditingController(
      text: existingBudget > 0
          ? existingBudget.toStringAsFixed(
              existingBudget == existingBudget.truncateToDouble() ? 0 : 2,
            )
          : '',
    );
    _iconKey = widget.existing?.iconKey ?? 'shopping';
    _colorValue =
        widget.existing?.colorValue ?? CategoryPresets.colorCatalog.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'من فضلك اكتب اسم القسم');
      return;
    }
    final rawBudget =
        ArabicNormalizer.normalizeDigits(_budgetController.text.trim())
            .replaceAll(',', '')
            .replaceAll('٫', '.');
    final parsedBudget = double.tryParse(rawBudget) ?? 0.0;
    Navigator.of(context).pop(
      CategoryEditorResult(
        name: name,
        iconKey: _iconKey,
        colorValue: _colorValue,
        monthlyBudget: parsedBudget > 0 ? parsedBudget : 0.0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final viewInsets = MediaQuery.of(context).viewInsets;
    final selectedColor = Color(_colorValue);
    final isEditing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: selectedColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    CategoryPresets.iconForKey(_iconKey),
                    color: selectedColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  isEditing ? 'تعديل القسم' : 'إضافة قسم جديد',
                  style: theme.textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('category_name_field'),
              controller: _nameController,
              autofocus: !isEditing,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                labelText: 'اسم القسم',
                hintText: 'مثال: صيدلية، جيم، ملابس، تبرعات',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('category_budget_field'),
                controller: _budgetController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'الميزانية الشهرية (اختياري)',
                  hintText: 'مثال: 2000 (اتركها فارغة بدون سقف)',
                  prefixIcon: Icon(Icons.savings_outlined),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'اختر اللون',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: CategoryPresets.colorCatalog.map((colorVal) {
                final selected = _colorValue == colorVal;
                final swatch = Color(colorVal);
                return InkWell(
                  onTap: () => setState(() => _colorValue = colorVal),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: colors.onSurface, width: 2.5)
                          : null,
                    ),
                    child: selected
                        ? const Icon(Icons.check_rounded,
                            color: Colors.white, size: 18)
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Text(
              'اختر الأيقونة',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 6,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: CategoryPresets.iconKeys.length,
              itemBuilder: (context, index) {
                final key = CategoryPresets.iconKeys[index];
                final icon = CategoryPresets.iconForKey(key);
                final selected = _iconKey == key;
                return Material(
                  color: selected
                      ? selectedColor.withValues(alpha: 0.18)
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _iconKey = key),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? selectedColor
                              : colors.outlineVariant.withValues(alpha: 0.6),
                          width: selected ? 1.8 : 1,
                        ),
                      ),
                      child: Icon(
                        icon,
                        size: 22,
                        color: selected
                            ? selectedColor
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('save_category_button'),
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(isEditing ? 'حفظ التعديلات' : 'إضافة القسم'),
            ),
          ],
        ),
      ),
    );
  }
}
