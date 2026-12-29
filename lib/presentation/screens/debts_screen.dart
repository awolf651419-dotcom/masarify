import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/debt_model.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/debts_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Full-screen Debts & Loans Ledger (`دفتر الديون والسلف`) tracking amounts
/// owed to the user (`ليّا`) and owed by the user (`عليّا`) with partial
/// repayments, due-date alerts, and optional expense/income auto-logging.
class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openDebtEditor({DebtModel? existing}) async {
    final result = await showModalBottomSheet<_DebtEditorResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DebtEditorSheet(existing: existing),
    );
    if (result == null || !mounted) return;

    final debtsProvider = context.read<DebtsProvider>();
    final expensesProvider = context.read<ExpensesProvider>();
    final incomesProvider = context.read<IncomesProvider>();

    if (existing == null) {
      await debtsProvider.addDebt(
        personName: result.personName,
        phone: result.phone,
        direction: result.direction,
        principalAmount: result.amount,
        reason: result.reason,
        note: result.note,
        dueDate: result.dueDate,
      );
      if (result.recordLedgerEntry) {
        if (result.direction == DebtDirection.owedToMe &&
            result.categoryId != null) {
          await expensesProvider.addExpense(
            amount: result.amount,
            categoryId: result.categoryId!,
            title: 'سلفة إلى ${result.personName}',
            note: result.reason.isNotEmpty ? result.reason : result.note,
          );
        } else if (result.direction == DebtDirection.owedByMe) {
          await incomesProvider.addIncome(
            amount: result.amount,
            type: IncomeType.advance,
            title: 'سلفة من ${result.personName}',
            note: result.reason.isNotEmpty ? result.reason : result.note,
          );
        }
      }
    } else {
      await debtsProvider.updateDebt(
        existing.copyWith(
          personName: result.personName,
          phone: result.phone,
          clearPhone: result.phone == null || result.phone!.isEmpty,
          direction: result.direction,
          principalAmount: result.amount,
          reason: result.reason,
          note: result.note,
          clearNote: result.note == null || result.note!.isEmpty,
          dueDate: result.dueDate,
          clearDueDate: result.dueDate == null,
        ),
      );
    }
  }

  Future<void> _openPaymentSheet(
    DebtModel debt, {
    bool prefillFull = false,
  }) async {
    final debtId = debt.id;
    if (debtId == null || debt.remainingAmount <= 0.005) return;

    final result = await showModalBottomSheet<_DebtPaymentResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DebtPaymentSheet(
        debt: debt,
        initialAmount: prefillFull ? debt.remainingAmount : null,
      ),
    );
    if (result == null || !mounted) return;

    int? linkedExpenseId;
    int? linkedIncomeId;
    if (result.logInLedger) {
      if (debt.direction == DebtDirection.owedByMe &&
          result.categoryId != null) {
        final exp = await context.read<ExpensesProvider>().addExpense(
              amount: result.amount,
              categoryId: result.categoryId!,
              title: 'سداد دين لـ ${debt.personName}',
              note: result.note ?? (debt.reason.isNotEmpty ? debt.reason : null),
              date: result.date,
            );
        linkedExpenseId = exp.id;
      } else if (debt.direction == DebtDirection.owedToMe) {
        final inc = await context.read<IncomesProvider>().addIncome(
              amount: result.amount,
              type: IncomeType.extra,
              title: 'تحصيل سلفة من ${debt.personName}',
              note: result.note ?? (debt.reason.isNotEmpty ? debt.reason : null),
              date: result.date,
            );
        linkedIncomeId = inc.id;
      }
    }

    if (!mounted) return;
    await context.read<DebtsProvider>().addPayment(
          debtId: debtId,
          amount: result.amount,
          date: result.date,
          note: result.note,
          linkedExpenseId: linkedExpenseId,
          linkedIncomeId: linkedIncomeId,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.logInLedger
              ? 'تم تسجيل الدفعة وربطها بالسجل المالي بنجاح'
              : 'تم تسجيل الدفعة بنجاح',
        ),
      ),
    );
  }

  Future<void> _settleFull(DebtModel debt) async {
    await _openPaymentSheet(debt, prefillFull: true);
  }

  Future<void> _openHistorySheet(DebtModel debt) async {
    if (debt.id == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DebtHistorySheet(
        debtId: debt.id!,
        onEdit: () {
          Navigator.of(context).pop();
          _openDebtEditor(existing: debt);
        },
        onDelete: () async {
          Navigator.of(context).pop();
          await _confirmDelete(debt);
        },
      ),
    );
  }

  Future<void> _confirmDelete(DebtModel debt) async {
    final id = debt.id;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف "${debt.personName}"'),
        content: const Text(
          'سيتم حذف هذا الدين وجميع دفعاته المسجلة في الدفتر. المصروفات أو الدخل المرتبط سابقاً سيبقى محفوظاً.',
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
    if (confirmed == true && mounted) {
      await context.read<DebtsProvider>().deleteDebt(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final debtsProvider = context.watch<DebtsProvider>();
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final items = debtsProvider.filteredDebts;
    final overdueCount = debtsProvider.overdueCount;
    final net = debtsProvider.netDebtPosition;

    return Scaffold(
      appBar: AppBar(
        title: const Text('دفتر الديون والسلف'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('fab_add_debt'),
        onPressed: () => _openDebtEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'إضافة دين / سلفة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: <Widget>[
          // Hero summary card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const <Color>[Color(0xFF0F3D3E), Color(0xFF115E59)]
                    : const <Color>[Color(0xFF0D9488), Color(0xFF0F766E)],
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'صافي موقف الديون',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: Color(0xFFCCFBF1),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      CurrencyFormatter.format(net, symbol: currency),
                      key: const Key('debts_net_total_text'),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _HeroStatBox(
                        label: 'ليّا عند الناس',
                        value: CurrencyFormatter.format(
                          debtsProvider.totalOwedToMe,
                          symbol: currency,
                        ),
                        valueKey: const Key('debts_owed_to_me_text'),
                        accent: const Color(0xFF86EFAC),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _HeroStatBox(
                        label: 'عليّا للناس',
                        value: CurrencyFormatter.format(
                          debtsProvider.totalOwedByMe,
                          symbol: currency,
                        ),
                        valueKey: const Key('debts_owed_by_me_text'),
                        accent: const Color(0xFFFCA5A5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (overdueCount > 0) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colors.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.alarm_rounded, color: colors.error, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      overdueCount == 1
                          ? 'يوجد دين واحد متأخر عن موعد سداده'
                          : 'يوجد $overdueCount ديون متأخرة عن موعد سدادها',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          // Filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: DebtFilterMode.values.map((mode) {
                final selected = debtsProvider.filterMode == mode;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    key: Key('debts_filter_${mode.key}'),
                    label: Text(mode.labelAr),
                    selected: selected,
                    onSelected: (_) => debtsProvider.setFilterMode(mode),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('debts_search_field'),
            controller: _searchController,
            onChanged: debtsProvider.setSearchQuery,
            decoration: InputDecoration(
              hintText: 'ابحث باسم الشخص أو السبب أو الهاتف...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        debtsProvider.setSearchQuery('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 34,
                  horizontal: 18,
                ),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.handshake_outlined,
                      size: 46,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      debtsProvider.filterMode == DebtFilterMode.settled
                          ? 'لا توجد ديون مسدّدة بعد'
                          : 'لا توجد ديون أو سلف مسجلة هنا',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'سجّل أي مبلغ لك عند الآخرين أو عليك لمتابعة الدفعات ومواعيد السداد.',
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
            ...items.map((debt) {
              return _DebtCard(
                debt: debt,
                currencySymbol: currency,
                onTap: () => _openHistorySheet(debt),
                onAddPayment: () => _openPaymentSheet(debt),
                onSettleFull: () => _settleFull(debt),
                onEdit: () => _openDebtEditor(existing: debt),
                onDelete: () => _confirmDelete(debt),
              );
            }),
        ],
      ),
    );
  }
}

class _HeroStatBox extends StatelessWidget {
  const _HeroStatBox({
    required this.label,
    required this.value,
    required this.accent,
    this.valueKey,
  });

  final String label;
  final String value;
  final Color accent;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: Color(0xFFE6FFFA),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                value,
                key: valueKey,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({
    required this.debt,
    required this.currencySymbol,
    required this.onTap,
    required this.onAddPayment,
    required this.onSettleFull,
    required this.onEdit,
    required this.onDelete,
  });

  final DebtModel debt;
  final String currencySymbol;
  final VoidCallback onTap;
  final VoidCallback onAddPayment;
  final VoidCallback onSettleFull;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final now = DateTime.now();
    final isOwedToMe = debt.direction == DebtDirection.owedToMe;
    final accent = debt.isSettled
        ? const Color(0xFF64748B)
        : (isOwedToMe ? const Color(0xFF16A34A) : colors.error);
    final overdue = debt.isOverdue(now);
    final daysUntil = debt.daysUntilDue(now);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        key: Key('debt_card_${debt.id}'),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        debt.isSettled
                            ? 'مسدّد'
                            : debt.direction.shortLabelAr,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          color: accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        debt.personName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'خيارات',
                      onSelected: (value) {
                        if (value == 'edit') onEdit();
                        if (value == 'delete') onDelete();
                      },
                      itemBuilder: (_) => const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'edit',
                          child: Text('تعديل'),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('حذف'),
                        ),
                      ],
                    ),
                  ],
                ),
                if (debt.reason.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    debt.reason,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'المتبقي: ${CurrencyFormatter.format(debt.remainingAmount, symbol: currencySymbol)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      'من ${CurrencyFormatter.format(debt.principalAmount, symbol: currencySymbol)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: debt.progressRatio,
                    minHeight: 7,
                    color: accent,
                    backgroundColor: colors.surfaceContainerHighest,
                  ),
                ),
                if (debt.dueDate != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Icon(
                        overdue ? Icons.warning_amber_rounded : Icons.event_rounded,
                        size: 15,
                        color: overdue ? colors.error : colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        overdue
                            ? 'متأخر ${daysUntil!.abs()} يوم · ${DatePeriodCalculator.formatShortDate(debt.dueDate!)}'
                            : 'موعد السداد: ${DatePeriodCalculator.formatShortDate(debt.dueDate!)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: overdue ? colors.error : colors.onSurfaceVariant,
                          fontWeight: overdue ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
                if (!debt.isSettled) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          key: Key('debt_add_payment_${debt.id}'),
                          onPressed: onAddPayment,
                          icon: const Icon(Icons.payments_outlined, size: 17),
                          label: const Text('تسجيل دفعة'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          key: Key('debt_settle_full_${debt.id}'),
                          onPressed: onSettleFull,
                          icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                          label: const Text('سداد كامل'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DebtEditorResult {
  const _DebtEditorResult({
    required this.personName,
    this.phone,
    required this.direction,
    required this.amount,
    required this.reason,
    this.note,
    this.dueDate,
    this.recordLedgerEntry = false,
    this.categoryId,
  });

  final String personName;
  final String? phone;
  final DebtDirection direction;
  final double amount;
  final String reason;
  final String? note;
  final DateTime? dueDate;
  final bool recordLedgerEntry;
  final int? categoryId;
}

class _DebtEditorSheet extends StatefulWidget {
  const _DebtEditorSheet({this.existing});

  final DebtModel? existing;

  @override
  State<_DebtEditorSheet> createState() => _DebtEditorSheetState();
}

class _DebtEditorSheetState extends State<_DebtEditorSheet> {
  final _personController = TextEditingController();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  final _phoneController = TextEditingController();
  final _noteController = TextEditingController();

  DebtDirection _direction = DebtDirection.owedToMe;
  DateTime? _dueDate;
  bool _recordLedgerEntry = false;
  int? _categoryId;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _personController.text = existing.personName;
      _amountController.text = existing.principalAmount.toStringAsFixed(
        existing.principalAmount == existing.principalAmount.roundToDouble()
            ? 0
            : 2,
      );
      _reasonController.text = existing.reason;
      _phoneController.text = existing.phone ?? '';
      _noteController.text = existing.note ?? '';
      _direction = existing.direction;
      _dueDate = existing.dueDate;
    }
    final cats = context.read<CategoriesProvider>().activeCategories;
    if (cats.isNotEmpty) _categoryId = cats.first.id;
  }

  @override
  void dispose() {
    _personController.dispose();
    _amountController.dispose();
    _reasonController.dispose();
    _phoneController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now.add(const Duration(days: 7)),
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  void _save() {
    final person = _personController.text.trim();
    final rawAmt = ArabicNormalizer.normalizeDigits(_amountController.text.trim())
        .replaceAll(',', '');
    final amount = double.tryParse(rawAmt);
    if (person.isEmpty) {
      setState(() => _error = 'أدخل اسم الشخص');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = 'أدخل مبلغاً صحيحاً أكبر من صفر');
      return;
    }
    Navigator.of(context).pop(
      _DebtEditorResult(
        personName: person,
        phone: _phoneController.text.trim(),
        direction: _direction,
        amount: amount,
        reason: _reasonController.text.trim(),
        note: _noteController.text.trim(),
        dueDate: _dueDate,
        recordLedgerEntry: widget.existing == null && _recordLedgerEntry,
        categoryId: _categoryId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<CategoriesProvider>().activeCategories;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.existing == null
                  ? 'إضافة دين / سلفة جديدة'
                  : 'تعديل الدين / السلفة',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            SegmentedButton<DebtDirection>(
              segments: const <ButtonSegment<DebtDirection>>[
                ButtonSegment<DebtDirection>(
                  value: DebtDirection.owedToMe,
                  label: Text('ليّا عند الناس'),
                  icon: Icon(Icons.call_received_rounded),
                ),
                ButtonSegment<DebtDirection>(
                  value: DebtDirection.owedByMe,
                  label: Text('عليّا للناس'),
                  icon: Icon(Icons.call_made_rounded),
                ),
              ],
              selected: <DebtDirection>{_direction},
              onSelectionChanged: (sel) {
                setState(() => _direction = sel.first);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('debt_person_field'),
              controller: _personController,
              decoration: const InputDecoration(
                labelText: 'اسم الشخص',
                hintText: 'مثال: أحمد محمد',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 10),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('debt_amount_field'),
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'المبلغ',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('debt_reason_field'),
              controller: _reasonController,
              decoration: const InputDecoration(
                labelText: 'السبب (اختياري)',
                hintText: 'مثال: سلفة طوارئ / حساب طلبات',
                prefixIcon: Icon(Icons.description_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'رقم الهاتف (اختياري)',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDueDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 17),
                    label: Text(
                      _dueDate == null
                          ? 'تحديد موعد السداد (اختياري)'
                          : 'موعد السداد: ${DatePeriodCalculator.formatShortDate(_dueDate!)}',
                    ),
                  ),
                ),
                if (_dueDate != null)
                  IconButton(
                    tooltip: 'إزالة التاريخ',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _dueDate = null),
                  ),
              ],
            ),
            if (widget.existing == null) ...<Widget>[
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _recordLedgerEntry,
                onChanged: (v) =>
                    setState(() => _recordLedgerEntry = v == true),
                title: Text(
                  _direction == DebtDirection.owedToMe
                      ? 'تسجيل المبلغ كمصروف الآن'
                      : 'تسجيل المبلغ كدخل (سلفة) الآن',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (_recordLedgerEntry &&
                  _direction == DebtDirection.owedToMe &&
                  categories.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'القسم'),
                  items: categories
                      .where((c) => c.id != null)
                      .map(
                        (c) => DropdownMenuItem<int>(
                          value: c.id!,
                          child: Text(c.name),
                        ),
                      )
                      .toList(),
                  onChanged: (val) => setState(() => _categoryId = val),
                ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('debt_save_button'),
              onPressed: _save,
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DebtPaymentResult {
  const _DebtPaymentResult({
    required this.amount,
    required this.date,
    this.note,
    required this.logInLedger,
    this.categoryId,
  });

  final double amount;
  final DateTime date;
  final String? note;
  final bool logInLedger;
  final int? categoryId;
}

class _DebtPaymentSheet extends StatefulWidget {
  const _DebtPaymentSheet({
    required this.debt,
    this.initialAmount,
  });

  final DebtModel debt;
  final double? initialAmount;

  @override
  State<_DebtPaymentSheet> createState() => _DebtPaymentSheetState();
}

class _DebtPaymentSheetState extends State<_DebtPaymentSheet> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final DateTime _date = DateTime.now();
  bool _logInLedger = true;
  int? _categoryId;
  String? _error;

  @override
  void initState() {
    super.initState();
    final init = widget.initialAmount;
    if (init != null && init > 0) {
      _amountController.text =
          init.toStringAsFixed(init == init.roundToDouble() ? 0 : 2);
    }
    final cats = context.read<CategoriesProvider>().activeCategories;
    if (cats.isNotEmpty) {
      _categoryId = cats.first.id;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _save() {
    final rawAmt = ArabicNormalizer.normalizeDigits(_amountController.text.trim())
        .replaceAll(',', '');
    final amount = double.tryParse(rawAmt);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'أدخل مبلغ دفعة صحيحاً');
      return;
    }
    Navigator.of(context).pop(
      _DebtPaymentResult(
        amount: amount,
        date: _date,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        logInLedger: _logInLedger,
        categoryId: _categoryId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<CategoriesProvider>().activeCategories;
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final isOwedByMe = widget.debt.direction == DebtDirection.owedByMe;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'تسجيل دفعة — ${widget.debt.personName}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'المتبقي حالياً: ${CurrencyFormatter.format(widget.debt.remainingAmount, symbol: currency)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('debt_payment_amount_field'),
                controller: _amountController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'مبلغ الدفعة',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                hintText: 'مثال: دفعة أولى كاش / إنستاباي',
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _logInLedger,
              onChanged: (v) => setState(() => _logInLedger = v == true),
              title: Text(
                isOwedByMe
                    ? 'تسجيل السداد كمصروف تلقائياً'
                    : 'تسجيل التحصيل كدخل تلقائياً',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (_logInLedger && isOwedByMe && categories.isNotEmpty)
              DropdownButtonFormField<int>(
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'قسم المصروف'),
                items: categories
                    .where((c) => c.id != null)
                    .map(
                      (c) => DropdownMenuItem<int>(
                        value: c.id!,
                        child: Text(c.name),
                      ),
                    )
                    .toList(),
                onChanged: (val) => setState(() => _categoryId = val),
              ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('debt_payment_confirm_button'),
              onPressed: _save,
              child: const Text('تأكيد تسجيل الدفعة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DebtHistorySheet extends StatelessWidget {
  const _DebtHistorySheet({
    required this.debtId,
    required this.onEdit,
    required this.onDelete,
  });

  final int debtId;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final debtsProvider = context.watch<DebtsProvider>();
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final debt = debtsProvider.debts.where((d) => d.id == debtId).firstOrNull;
    final payments = debtsProvider.paymentsForDebt(debtId);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (debt == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    debt.personName,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'تعديل',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'حذف',
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline_rounded, color: colors.error),
                ),
              ],
            ),
            Text(
              '${debt.direction.labelAr} · الإجمالي: ${CurrencyFormatter.format(debt.principalAmount, symbol: currency)} · المتبقي: ${CurrencyFormatter.format(debt.remainingAmount, symbol: currency)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (debt.phone != null && debt.phone!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'الهاتف: ${debt.phone}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (debt.reason.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'السبب: ${debt.reason}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'سجل الدفعات (${payments.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (payments.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'لا توجد دفعات مسجلة بعد.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ...payments.map((p) {
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.receipt_long_rounded),
                    title: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          CurrencyFormatter.format(p.amount, symbol: currency),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    subtitle: Text(
                      '${DatePeriodCalculator.formatShortDate(p.date)}${p.note != null ? " · ${p.note}" : ""}',
                    ),
                    trailing: IconButton(
                      tooltip: 'حذف الدفعة',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: colors.error,
                        size: 20,
                      ),
                      onPressed: p.id == null
                          ? null
                          : () => debtsProvider.deletePayment(p.id!),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
