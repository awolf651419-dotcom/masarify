import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/expense_filter.dart';

/// Bottom sheet for filtering and sorting expenses.
class FilterBottomSheet extends StatefulWidget {
  const FilterBottomSheet({
    super.key,
    required this.initialFilter,
    required this.categories,
    required this.currencySymbol,
  });

  final ExpenseFilter initialFilter;
  final List<CategoryModel> categories;
  final String currencySymbol;

  static Future<ExpenseFilter?> show(
    BuildContext context, {
    required ExpenseFilter initialFilter,
    required List<CategoryModel> categories,
    required String currencySymbol,
  }) {
    return showModalBottomSheet<ExpenseFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FilterBottomSheet(
        initialFilter: initialFilter,
        categories: categories,
        currencySymbol: currencySymbol,
      ),
    );
  }

  @override
  State<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends State<FilterBottomSheet> {
  late Set<int> _selectedCategories;
  late ExpenseSort _sort;
  late TextEditingController _minController;
  late TextEditingController _maxController;
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    _selectedCategories = Set<int>.from(widget.initialFilter.categoryIds);
    _sort = widget.initialFilter.sort;
    _minController = TextEditingController(
      text: widget.initialFilter.minAmount?.toString() ?? '',
    );
    _maxController = TextEditingController(
      text: widget.initialFilter.maxAmount?.toString() ?? '',
    );
    _startDate = widget.initialFilter.customStartDate;
    _endDate = widget.initialFilter.customEndDate;
  }

  @override
  void dispose() {
    _minController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart
        ? (_startDate ?? _endDate ?? DateTime.now())
        : (_endDate ?? _startDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ar'),
      helpText: isStart ? 'اختر تاريخ البداية' : 'اختر تاريخ النهاية',
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = picked;
        }
      } else {
        _endDate = picked;
        if (_startDate != null && _startDate!.isAfter(picked)) {
          _startDate = picked;
        }
      }
    });
  }

  void _apply() {
    final minVal = double.tryParse(
      ArabicNormalizer.normalizeDigits(_minController.text.trim()),
    );
    final maxVal = double.tryParse(
      ArabicNormalizer.normalizeDigits(_maxController.text.trim()),
    );

    final next = ExpenseFilter(
      searchQuery: widget.initialFilter.searchQuery,
      categoryIds: _selectedCategories,
      minAmount: (minVal != null && minVal >= 0) ? minVal : null,
      maxAmount: (maxVal != null && maxVal >= 0) ? maxVal : null,
      customStartDate: _startDate,
      customEndDate: _endDate,
      sort: _sort,
    );
    Navigator.of(context).pop(next);
  }

  void _reset() {
    setState(() {
      _selectedCategories.clear();
      _sort = ExpenseSort.newest;
      _minController.clear();
      _maxController.clear();
      _startDate = null;
      _endDate = null;
    });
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
            Row(
              children: <Widget>[
                Text(
                  'تصفية وترتيب المصروفات',
                  style: theme.textTheme.titleLarge,
                ),
                const Spacer(),
                TextButton(
                  onPressed: _reset,
                  child: const Text('إعادة تعيين'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'الترتيب',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ExpenseSort.values.map((option) {
                final selected = _sort == option;
                return ChoiceChip(
                  label: Text(option.labelAr),
                  selected: selected,
                  onSelected: (_) => setState(() => _sort = option),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              'الأقسام',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.categories.map((cat) {
                final id = cat.id;
                if (id == null) return const SizedBox.shrink();
                final selected = _selectedCategories.contains(id);
                return FilterChip(
                  avatar: Icon(
                    cat.icon,
                    size: 16,
                    color: selected ? cat.color : colors.onSurfaceVariant,
                  ),
                  label: Text(cat.name),
                  selected: selected,
                  selectedColor: cat.color.withValues(alpha: 0.18),
                  checkmarkColor: cat.color,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedCategories.add(id);
                      } else {
                        _selectedCategories.remove(id);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              'نطاق المبلغ (${widget.currencySymbol})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _minController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'الحد الأدنى',
                      hintText: '0',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _maxController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'الحد الأقصى',
                      hintText: 'مثال: 500',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Text(
                  'نطاق تاريخ مخصص',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (_startDate != null || _endDate != null)
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _startDate = null;
                      _endDate = null;
                    }),
                    icon: const Icon(Icons.clear_rounded, size: 16),
                    label: const Text('مسح التاريخ'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(isStart: true),
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(
                      _startDate != null
                          ? DatePeriodCalculator.formatShortDate(_startDate!)
                          : 'من تاريخ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(isStart: false),
                    icon: const Icon(Icons.event_rounded, size: 16),
                    label: Text(
                      _endDate != null
                          ? DatePeriodCalculator.formatShortDate(_endDate!)
                          : 'إلى تاريخ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('apply_filters_button'),
              onPressed: _apply,
              icon: const Icon(Icons.check_rounded),
              label: const Text('تطبيق الفلاتر'),
            ),
          ],
        ),
      ),
    );
  }
}
