import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/receipts/receipt_parser.dart';
import 'package:masarify/core/receipts/receipt_platform_bridge.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/calculator_engine.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/presentation/widgets/calculator_pad.dart';
import 'package:masarify/presentation/widgets/category_editor_sheet.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:provider/provider.dart';

/// Full-screen form for adding a new expense or editing an existing one,
/// featuring an inline arithmetic calculator, receipt scanning/OCR, and inline
/// category creation.
class AddEditExpenseScreen extends StatefulWidget {
  const AddEditExpenseScreen({
    super.key,
    this.existing,
    this.initialAmount,
    this.initialTitle,
    this.initialCategoryId,
    this.initialNote,
    this.initialDate,
    this.startWithCalculator = false,
  });

  final ExpenseModel? existing;
  final double? initialAmount;
  final String? initialTitle;
  final int? initialCategoryId;
  final String? initialNote;
  final DateTime? initialDate;
  final bool startWithCalculator;

  @override
  State<AddEditExpenseScreen> createState() => _AddEditExpenseScreenState();
}

class _AddEditExpenseScreenState extends State<AddEditExpenseScreen> {
  final _amountController = TextEditingController();
  final _titleController = TextEditingController();
  final _noteController = TextEditingController();
  final _calcEngine = CalculatorEngine();

  bool _showCalculator = false;
  bool _isSaving = false;
  bool _isScanningReceipt = false;
  bool _updatingAmountProgrammatically = false;
  int? _selectedCategoryId;
  DateTime _selectedDate = DateTime.now();
  String? _savedExpression;
  String? _receiptImagePath;
  List<double> _ocrCandidates = const <double>[];
  String? _ocrStatusMessage;
  String? _amountError;
  String? _categoryError;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _setAmountText(CalculatorEngine.formatValue(existing.amount));
      _titleController.text = existing.title;
      _noteController.text = existing.note ?? '';
      _selectedCategoryId = existing.categoryId;
      _selectedDate = existing.date;
      _savedExpression = existing.calculationExpression;
      _receiptImagePath = existing.receiptImagePath;
      _calcEngine.setInitialAmount(
        existing.amount,
        existingExpression: existing.calculationExpression,
      );
    } else {
      _showCalculator = widget.startWithCalculator;
      final initialAmount = widget.initialAmount;
      if (initialAmount != null && initialAmount > 0) {
        _setAmountText(CalculatorEngine.formatValue(initialAmount));
        _calcEngine.setInitialAmount(initialAmount);
      }
      final initialTitle = widget.initialTitle;
      if (initialTitle != null && initialTitle.isNotEmpty) {
        _titleController.text = initialTitle;
      }
      final initialNote = widget.initialNote;
      if (initialNote != null && initialNote.isNotEmpty) {
        _noteController.text = initialNote;
      }
      if (widget.initialDate != null) {
        _selectedDate = widget.initialDate!;
      }
      final categories = context.read<CategoriesProvider>().activeCategories;
      final requestedCatId = widget.initialCategoryId;
      if (requestedCatId != null &&
          categories.any((c) => c.id == requestedCatId)) {
        _selectedCategoryId = requestedCatId;
      } else if (categories.isNotEmpty) {
        _selectedCategoryId = categories.first.id;
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _setAmountText(String value) {
    _updatingAmountProgrammatically = true;
    _amountController.text = value;
    _amountController.selection = TextSelection.fromPosition(
      TextPosition(offset: value.length),
    );
    _updatingAmountProgrammatically = false;
  }

  Future<void> _scanReceipt({required bool fromCamera}) async {
    if (_isScanningReceipt) return;
    final bridge = context.read<ReceiptPlatformBridge>();
    setState(() {
      _isScanningReceipt = true;
      _ocrStatusMessage = null;
    });
    try {
      final path = fromCamera
          ? await bridge.captureReceiptImage()
          : await bridge.pickReceiptImage();
      if (!mounted) return;
      if (path == null || path.trim().isEmpty) {
        setState(() => _isScanningReceipt = false);
        return;
      }
      final rawText = await bridge.recognizeText(path);
      if (!mounted) return;
      final parsed = ReceiptParser.parse(rawText);
      setState(() {
        _receiptImagePath = path;
        _ocrCandidates = parsed.candidateAmounts;
        if (parsed.detectedAmount != null && parsed.detectedAmount! > 0) {
          _setAmountText(CalculatorEngine.formatValue(parsed.detectedAmount!));
          _calcEngine.setInitialAmount(parsed.detectedAmount!);
          _savedExpression = null;
          _amountError = null;
        }
        if (_titleController.text.trim().isEmpty &&
            parsed.detectedTitle != null &&
            parsed.detectedTitle!.trim().isNotEmpty) {
          _titleController.text = parsed.detectedTitle!.trim();
        }
        if (parsed.detectedDate != null) {
          _selectedDate = DateTime(
            parsed.detectedDate!.year,
            parsed.detectedDate!.month,
            parsed.detectedDate!.day,
            _selectedDate.hour,
            _selectedDate.minute,
          );
        }
        _ocrStatusMessage = parsed.detectedAmount != null
            ? 'تمت قراءة الفاتورة بنجاح! راجع المبلغ أو اختر من القيم المقترحة.'
            : 'تم إرفاق الصورة. لم يُرصد إجمالي واضح — أدخل المبلغ يدوياً.';
        _isScanningReceipt = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isScanningReceipt = false;
        _ocrStatusMessage = 'تعذر قراءة الصورة حالياً.';
      });
    }
  }

  void _openReceiptPreview() {
    final path = _receiptImagePath;
    if (path == null || path.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AppBar(
              title: const Text('صورة الإيصال'),
              automaticallyImplyLeading: false,
              actions: <Widget>[
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 500),
              child: InteractiveViewer(
                child: Image.file(
                  File(path),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(32),
                    child: Icon(Icons.broken_image_outlined, size: 64),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleCalculator() {
    FocusScope.of(context).unfocus();
    setState(() {
      if (!_showCalculator) {
        final raw = ArabicNormalizer.normalizeDigits(_amountController.text.trim());
        final current = double.tryParse(raw) ?? 0;
        if (_calcEngine.isEmpty && current > 0) {
          _calcEngine.setInitialAmount(current, existingExpression: _savedExpression);
        } else if (!_calcEngine.isEmpty &&
            current > 0 &&
            _savedExpression == null) {
          _calcEngine.setInitialAmount(current);
        }
      }
      _showCalculator = !_showCalculator;
      _amountError = null;
    });
  }

  void _onCalculatorChanged() {
    final result = _calcEngine.evaluate(ignoreTrailingOperator: true);
    setState(() {
      _amountError = null;
      if (result.hasValue) {
        _setAmountText(CalculatorEngine.formatValue(result.value!));
        _savedExpression = CalculatorEngine.hasOperation(_calcEngine.expression)
            ? _calcEngine.formattedExpression
            : null;
      } else if (_calcEngine.isEmpty) {
        _setAmountText('');
        _savedExpression = null;
      }
    });
  }

  void _onCalculatorApplied(({double amount, String? expression}) data) {
    setState(() {
      _setAmountText(CalculatorEngine.formatValue(data.amount));
      _savedExpression = data.expression;
      _showCalculator = false;
      _amountError = null;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ar'),
      helpText: 'اختر تاريخ المصروف',
    );
    if (picked == null) return;
    setState(() {
      _selectedDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _selectedDate.hour,
        _selectedDate.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDate),
      helpText: 'اختر وقت المصروف',
    );
    if (picked == null) return;
    setState(() {
      _selectedDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _createCategoryInline() async {
    final result = await CategoryEditorSheet.show(context);
    if (result == null || !mounted) return;
    final created = await context.read<CategoriesProvider>().addCategory(
          name: result.name,
          iconKey: result.iconKey,
          colorValue: result.colorValue,
          monthlyBudget: result.monthlyBudget,
        );
    setState(() {
      _selectedCategoryId = created.id;
      _categoryError = null;
    });
  }

  Future<void> _save() async {
    if (_isSaving) return;

    // If calculator is open and contains an arithmetic expression, evaluate it.
    if (_showCalculator && !_calcEngine.isEmpty) {
      final calcResult = _calcEngine.evaluate(ignoreTrailingOperator: true);
      if (calcResult.hasError) {
        setState(() => _amountError = calcResult.error);
        return;
      }
      if (calcResult.hasValue) {
        _setAmountText(CalculatorEngine.formatValue(calcResult.value!));
        _savedExpression = CalculatorEngine.hasOperation(_calcEngine.expression)
            ? _calcEngine.formattedExpression
            : null;
      }
    }

    final rawAmount =
        ArabicNormalizer.normalizeDigits(_amountController.text.trim());
    final amount = double.tryParse(rawAmount);

    if (amount == null || amount <= 0) {
      setState(() => _amountError = 'أدخل مبلغاً أكبر من صفر');
      return;
    }

    if (_selectedCategoryId == null) {
      setState(() => _categoryError = 'اختر قسماً للمصروف');
      return;
    }

    setState(() => _isSaving = true);
    final expensesProvider = context.read<ExpensesProvider>();
    final categoriesProvider = context.read<CategoriesProvider>();
    final familyProvider = context.read<FamilyProvider>();
    final settings = context.read<SettingsProvider>();

    try {
      final ExpenseModel savedExpense;
      if (_isEditing) {
        final updated = widget.existing!.copyWith(
          amount: CalculatorEngine.roundClean(amount),
          categoryId: _selectedCategoryId!,
          title: _titleController.text.trim(),
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          clearNote: _noteController.text.trim().isEmpty,
          calculationExpression: _savedExpression,
          clearCalculationExpression: _savedExpression == null,
          date: _selectedDate,
          familyId: settings.activeFamilyId.isEmpty
              ? null
              : settings.activeFamilyId,
          memberRole: settings.familyRole.key,
          memberName: settings.userDisplayName,
          receiptImagePath: _receiptImagePath,
          clearReceiptImagePath: _receiptImagePath == null,
        );
        await expensesProvider.updateExpense(updated);
        savedExpense = updated;
      } else {
        savedExpense = await expensesProvider.addExpense(
          amount: CalculatorEngine.roundClean(amount),
          categoryId: _selectedCategoryId!,
          title: _titleController.text.trim(),
          note: _noteController.text.trim(),
          calculationExpression: _savedExpression,
          date: _selectedDate,
          receiptImagePath: _receiptImagePath,
        );
      }

      final cat = categoriesProvider.categoryById(_selectedCategoryId!);
      if (cat != null && familyProvider.isLinkedToFamily) {
        await familyProvider.syncExpenseToFamily(
          expense: savedExpense,
          category: cat,
          memberName: settings.userDisplayName,
          role: settings.familyRole,
        );
      }

      if (mounted && cat != null && cat.id != null && cat.monthlyBudget > 0) {
        final spent = expensesProvider.spentByCategoryId[cat.id!] ?? 0.0;
        final pct = (spent / cat.monthlyBudget) * 100.0;
        if (pct >= 80.0) {
          final isExceeded = pct >= 100.0;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isExceeded
                    ? 'تنبيه: تجاوزت ميزانية قسم "${cat.name}" (${pct.toStringAsFixed(0)}%)'
                    : 'تنبيه: وصلت إلى ${pct.toStringAsFixed(0)}% من ميزانية قسم "${cat.name}"',
              ),
            ),
          );
        }
      }

      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final existing = widget.existing;
    if (existing?.id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المصروف'),
        content: const Text('هل أنت متأكد من حذف هذا المصروف؟'),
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
    if (confirmed != true || !mounted) return;
    final familyProvider = context.read<FamilyProvider>();
    await context.read<ExpensesProvider>().deleteExpense(existing!.id!);
    if (familyProvider.isLinkedToFamily) {
      await familyProvider.deleteExpenseFromFamily(existing);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final categoriesProvider = context.watch<CategoriesProvider>();
    final currency = context.watch<SettingsProvider>().currencySymbol;

    final categories = categoriesProvider.activeCategories.toList();
    // Preserve display of an archived category when editing an old expense.
    if (_selectedCategoryId != null &&
        categories.every((c) => c.id != _selectedCategoryId)) {
      final archivedCat = categoriesProvider.categoryById(_selectedCategoryId!);
      if (archivedCat != null) categories.add(archivedCat);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'تعديل مصروف' : 'إضافة مصروف جديد'),
        actions: <Widget>[
          if (_isEditing)
            IconButton(
              tooltip: 'حذف المصروف',
              icon: Icon(Icons.delete_outline_rounded, color: colors.error),
              onPressed: _confirmDelete,
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: <Widget>[
            // Amount & inline calculator card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'المبلغ',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        FilledButton.tonalIcon(
                          key: const Key('toggle_calculator_button'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            backgroundColor: _showCalculator
                                ? colors.primary
                                : colors.primary.withValues(alpha: 0.12),
                            foregroundColor: _showCalculator
                                ? colors.onPrimary
                                : colors.primary,
                          ),
                          onPressed: _toggleCalculator,
                          icon: Icon(
                            _showCalculator
                                ? Icons.keyboard_hide_rounded
                                : Icons.calculate_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _showCalculator ? 'إخفاء الآلة' : 'آلة حاسبة',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        key: const Key('expense_amount_field'),
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                        onChanged: (_) {
                          if (_updatingAmountProgrammatically) return;
                          setState(() {
                            _savedExpression = null;
                            _amountError = null;
                            final raw = ArabicNormalizer.normalizeDigits(
                              _amountController.text.trim(),
                            );
                            final val = double.tryParse(raw);
                            if (val != null) {
                              _calcEngine.setInitialAmount(val);
                            } else {
                              _calcEngine.clear();
                            }
                          });
                        },
                        decoration: InputDecoration(
                          hintText: '0',
                          suffixText: currency,
                          suffixStyle: theme.textTheme.titleMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                          errorText: _amountError,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                    if (_savedExpression != null && !_showCalculator) ...<Widget>[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Chip(
                          avatar: Icon(
                            Icons.calculate_outlined,
                            size: 16,
                            color: colors.primary,
                          ),
                          label: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              _savedExpression!,
                              style: TextStyle(
                                color: colors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          onDeleted: () =>
                              setState(() => _savedExpression = null),
                        ),
                      ),
                    ],
                    if (_showCalculator) ...<Widget>[
                      const SizedBox(height: 12),
                      CalculatorPad(
                        engine: _calcEngine,
                        currencySymbol: currency,
                        onChanged: _onCalculatorChanged,
                        onApply: _onCalculatorApplied,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Category selector card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'القسم',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          key: const Key('inline_add_category_button'),
                          onPressed: _createCategoryInline,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('قسم جديد'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((cat) {
                        final id = cat.id;
                        final selected = _selectedCategoryId == id;
                        return InkWell(
                          key: Key('cat_chip_${cat.name}'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() {
                            _selectedCategoryId = id;
                            _categoryError = null;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? cat.color.withValues(alpha: 0.18)
                                  : colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? cat.color
                                    : colors.outlineVariant
                                        .withValues(alpha: 0.7),
                                width: selected ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  cat.icon,
                                  size: 18,
                                  color: selected
                                      ? cat.color
                                      : colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  cat.name,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? cat.color
                                        : colors.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    if (_categoryError != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        _categoryError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Details card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'التفاصيل',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('expense_title_field'),
                      controller: _titleController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'الوصف (اختياري)',
                        hintText: 'مثال: غداء، ميكروباص، شحن الباقة',
                        prefixIcon: Icon(Icons.edit_note_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickDate,
                            icon: const Icon(
                              Icons.calendar_today_rounded,
                              size: 18,
                            ),
                            label: Text(
                              DatePeriodCalculator.formatShortDate(
                                _selectedDate,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickTime,
                            icon: const Icon(
                              Icons.schedule_rounded,
                              size: 18,
                            ),
                            label: Text(
                              DatePeriodCalculator.formatTime(_selectedDate),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظات إضافية (اختياري)',
                        hintText: 'تفاصيل أخرى تريد تذكرها',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Receipt OCR & attachment card
            Card(
              key: const Key('receipt_section_card'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.document_scanner_rounded,
                          size: 20,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'الفاتورة / مسح ضوئي (OCR)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('scan_receipt_camera_button'),
                            onPressed: _isScanningReceipt
                                ? null
                                : () => _scanReceipt(fromCamera: true),
                            icon: const Icon(
                              Icons.camera_alt_outlined,
                              size: 18,
                            ),
                            label: const Text(
                              'تصوير فاتورة',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('pick_receipt_gallery_button'),
                            onPressed: _isScanningReceipt
                                ? null
                                : () => _scanReceipt(fromCamera: false),
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 18,
                            ),
                            label: const Text(
                              'من المعرض',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_isScanningReceipt) ...<Widget>[
                      const SizedBox(height: 10),
                      const Row(
                        children: <Widget>[
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text('جاري قراءة بيانات الفاتورة...'),
                          ),
                        ],
                      ),
                    ],
                    if (_ocrStatusMessage != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        _ocrStatusMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (_ocrCandidates.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        'مبالغ مقترحة من الفاتورة:',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: List<Widget>.generate(
                          _ocrCandidates.length,
                          (idx) {
                            final candidate = _ocrCandidates[idx];
                            return ActionChip(
                              key: Key('ocr_amount_chip_$idx'),
                              label: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  CurrencyFormatter.format(
                                    candidate,
                                    symbol: currency,
                                  ),
                                ),
                              ),
                              onPressed: () {
                                setState(() {
                                  _setAmountText(
                                    CalculatorEngine.formatValue(candidate),
                                  );
                                  _calcEngine.setInitialAmount(candidate);
                                  _savedExpression = null;
                                  _amountError = null;
                                });
                              },
                            );
                          },
                        ),
                      ),
                    ],
                    if (_receiptImagePath != null &&
                        _receiptImagePath!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _openReceiptPreview,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(
                                File(_receiptImagePath!),
                                width: 72,
                                height: 72,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 72,
                                  height: 72,
                                  color: colors.surfaceContainerHighest,
                                  child: Icon(
                                    Icons.receipt_long_rounded,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Text(
                                  'تم إرفاق صورة الإيصال',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                TextButton(
                                  onPressed: _openReceiptPreview,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text('معاينة الصورة'),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: const Key('remove_receipt_button'),
                            tooltip: 'إزالة الإيصال',
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: colors.error,
                            ),
                            onPressed: () {
                              setState(() {
                                _receiptImagePath = null;
                                _ocrCandidates = const <double>[];
                                _ocrStatusMessage = null;
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('save_expense_button'),
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(_isEditing ? 'حفظ التعديلات' : 'حفظ المصروف'),
            ),
          ],
        ),
      ),
    );
  }
}
