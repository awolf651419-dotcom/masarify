import 'package:masarify/core/constants/category_presets.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Detailed real-time breakdown screen for a family member (Wife / Child)
/// showing allowance/bonuses, spent by category, days pace, and expense list.
class MemberDetailScreen extends StatelessWidget {
  const MemberDetailScreen({
    super.key,
    required this.memberKey,
    required this.memberName,
    required this.memberRole,
    this.fallbackAllowance = 0.0,
    this.localId,
  });

  final String memberKey;
  final String memberName;
  final FamilyRole memberRole;
  final double fallbackAllowance;
  final int? localId;

  Future<void> _assignAllowance(BuildContext context) async {
    final result = await showDialog<({
      IncomeType type,
      double amount,
      String title,
      bool logAsFatherExpense,
    })>(
      context: context,
      builder: (_) => _AssignMemberIncomeDialog(memberName: memberName),
    );
    if (result == null || !context.mounted) return;

    final familyProvider = context.read<FamilyProvider>();
    final expensesProvider = context.read<ExpensesProvider>();
    final categoriesProvider = context.read<CategoriesProvider>();

    try {
      if (familyProvider.isLinkedToFamily && familyProvider.isSignedIn) {
        await familyProvider.assignMemberIncome(
          targetMemberKey: memberKey,
          targetMemberName: memberName,
          type: result.type,
          amount: result.amount,
          title: result.title,
        );
      } else if (localId != null) {
        final existing = familyProvider.localMembers
            .where((m) => m.id == localId)
            .firstOrNull;
        if (existing != null) {
          await familyProvider.updateLocalMember(
            existing.copyWith(
              monthlyAllowance: existing.monthlyAllowance + result.amount,
            ),
          );
        }
      } else {
        throw StateError('اربط حسابك بمجموعة الأسرة أولاً لإرسال الرصيد.');
      }

      if (result.logAsFatherExpense) {
        final cats = categoriesProvider.activeCategories;
        if (cats.isNotEmpty) {
          final fallbackCat = cats.firstWhere(
            (c) => c.iconKey == 'wallet' || c.name.contains('مصروف'),
            orElse: () => cats.first,
          );
          if (fallbackCat.id != null) {
            await expensesProvider.addExpense(
              amount: result.amount,
              categoryId: fallbackCat.id!,
              title: result.title.isNotEmpty
                  ? '${result.title} ($memberName)'
                  : '${result.type.labelAr} - $memberName',
            );
          }
        }
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تسجيل ${result.type.labelAr} لـ $memberName بنجاح',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إرسال الرصيد: $e')),
        );
      }
    }
  }

  Future<void> _editIncome(
    BuildContext context,
    FamilyIncomeEntry income,
  ) async {
    final result = await showDialog<({
      IncomeType type,
      double amount,
      String title,
      bool logAsFatherExpense,
    })>(
      context: context,
      builder: (_) => _AssignMemberIncomeDialog(
        memberName: memberName,
        existingIncome: income,
      ),
    );
    if (result == null || !context.mounted) return;

    await context.read<FamilyProvider>().updateFamilyIncome(
          FamilyIncomeEntry(
            id: income.id,
            familyId: income.familyId,
            targetMemberUid: income.targetMemberUid,
            targetMemberName: income.targetMemberName,
            createdByUid: income.createdByUid,
            typeKey: result.type.key,
            amount: result.amount,
            title: result.title,
            note: income.note,
            date: income.date,
            createdAt: income.createdAt,
            updatedAt: DateTime.now(),
          ),
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تعديل البند بنجاح')),
      );
    }
  }

  Future<void> _confirmDeleteIncome(
    BuildContext context,
    FamilyIncomeEntry income,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف البند'),
        content: const Text('هل أنت متأكد من حذف هذا المصروف/المكافأة المرسل؟'),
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
    if (confirmed != true || !context.mounted) return;
    await context.read<FamilyProvider>().deleteFamilyIncomeById(income.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف البند بنجاح')),
      );
    }
  }

  Future<void> _confirmDeleteExpense(
    BuildContext context,
    FamilyExpenseEntry expense,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المصروف'),
        content: Text(
          'هل أنت متأكد من حذف "${expense.title.isNotEmpty ? expense.title : expense.categoryName}" من حساب المتابعة؟',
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
    if (confirmed != true || !context.mounted) return;
    await context.read<FamilyProvider>().deleteFamilyExpenseById(expense.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف المصروف من سجل المتابعة')),
      );
    }
  }

  Future<void> _confirmDeleteLocalMember(BuildContext context) async {
    final id = localId;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف فرد الأسرة'),
        content: Text('هل أنت متأكد من حذف "$memberName"؟'),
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
    if (confirmed != true || !context.mounted) return;
    await context.read<FamilyProvider>().deleteLocalMember(id);
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final familyProvider = context.watch<FamilyProvider>();
    final expensesProvider = context.watch<ExpensesProvider>();
    final settings = context.watch<SettingsProvider>();
    final currency = settings.currencySymbol;
    final range = expensesProvider.currentRange;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canManageCloud = familyProvider.isFamilyOwner;
    final currentUid = familyProvider.currentUser?.uid;
    final lastSyncedAt = familyProvider.lastSyncedAt;

    final expenses = familyProvider.expensesForMember(memberKey, range);
    final incomes = familyProvider.incomesForMember(memberKey, range);

    final totalSpent = expenses.fold<double>(0.0, (sum, e) => sum + e.amount);
    final assignedFromCloud =
        incomes.fold<double>(0.0, (sum, i) => sum + i.amount);
    final totalAssigned =
        assignedFromCloud > 0 ? assignedFromCloud : fallbackAllowance;

    final budget = BudgetCalculator.compute(
      totalIncome: totalAssigned,
      totalSpent: totalSpent,
      range: range,
    );

    // Group expenses by category name for "صرفت إيه وفي الأقسام المختلفة"
    final catTotals = <String, ({double total, int count, String iconKey, int colorValue})>{};
    for (final e in expenses) {
      final existing = catTotals[e.categoryName];
      catTotals[e.categoryName] = (
        total: (existing?.total ?? 0.0) + e.amount,
        count: (existing?.count ?? 0) + 1,
        iconKey: e.categoryIconKey,
        colorValue: e.categoryColorValue,
      );
    }
    final catEntries = catTotals.entries.toList()
      ..sort((a, b) => b.value.total.compareTo(a.value.total));

    return Scaffold(
      appBar: AppBar(
        title: Text('$memberName · ${memberRole.shortLabelAr}'),
        actions: <Widget>[
          IconButton(
            key: const Key('member_detail_refresh_button'),
            tooltip: 'تحديث',
            onPressed: familyProvider.isRefreshing
                ? null
                : () => familyProvider.refreshFamily(showIndicator: true),
            icon: familyProvider.isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          if (localId != null)
            IconButton(
              key: const Key('member_detail_delete_local_button'),
              tooltip: 'حذف الفرد',
              onPressed: () => _confirmDeleteLocalMember(context),
              icon: Icon(Icons.delete_outline_rounded, color: colors.error),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('member_detail_add_income_fab'),
        onPressed: () => _assignAllowance(context),
        icon: const Icon(Icons.add_card_rounded),
        label: const Text(
          'إضافة مصروف / رصيد',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => familyProvider.refreshFamily(showIndicator: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: <Widget>[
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
                            DatePeriodCalculator.formatPeriodLabel(
                              range,
                              monthStartDay: settings.monthStartDay,
                            ),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (lastSyncedAt != null)
                          Text(
                            'آخر تحديث: ${DatePeriodCalculator.formatTime(lastSyncedAt)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _MiniStat(
                          label: 'المصروف والرصيد',
                          value: CurrencyFormatter.format(
                            totalAssigned,
                            symbol: currency,
                          ),
                          color: const Color(0xFF2563EB),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniStat(
                          label: 'تم صرفه',
                          value: CurrencyFormatter.format(
                            totalSpent,
                            symbol: currency,
                          ),
                          color: const Color(0xFFEA580C),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniStat(
                          label: 'المتبقي',
                          value: CurrencyFormatter.format(
                            budget.remainingBalance,
                            symbol: currency,
                          ),
                          color: budget.isOverBudget
                              ? colors.error
                              : const Color(0xFF16A34A),
                        ),
                      ),
                    ],
                  ),
                  if (budget.hasBudget) ...<Widget>[
                    const SizedBox(height: 12),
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
                      'نسبة الصرف ${budget.spentPercentage.toStringAsFixed(0)}% مقابل ${budget.daysElapsedPercentage.toStringAsFixed(0)}% من الأيام (يوم ${budget.elapsedDays} من ${budget.totalDays})',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'المصروف والرصيد الإضافي المرسل',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('member_detail_inline_add_income_button'),
                onPressed: () => _assignAllowance(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (incomes.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'لم يُرسل مصروف أو رصيد إضافي في هذه الفترة بعد.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'أي مصروف أو رصيد إضافي تضيفه هنا سيظهر تلقائياً في حساب $memberName.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...<Widget>[
            ...incomes.map((inc) {
              final type = IncomeType.fromKey(inc.typeKey);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: type.color.withValues(alpha: 0.14),
                      child: Icon(type.icon, color: type.color, size: 20),
                    ),
                    title: Text(
                      inc.title.isNotEmpty ? inc.title : type.labelAr,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${type.labelAr} · ${DatePeriodCalculator.formatShortDate(inc.date)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            CurrencyFormatter.format(
                              inc.amount,
                              symbol: currency,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                        ),
                        if (canManageCloud) ...<Widget>[
                          IconButton(
                            key: Key('edit_family_income_${inc.id}'),
                            tooltip: 'تعديل البند',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _editIncome(context, inc),
                          ),
                          IconButton(
                            key: Key('delete_family_income_${inc.id}'),
                            tooltip: 'حذف البند',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colors.error,
                            ),
                            onPressed: () =>
                                _confirmDeleteIncome(context, inc),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
          ],
          Text(
            'التوزيع على الأقسام',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: catEntries.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('لا توجد مصروفات مسجلة في هذه الفترة بعد'),
                      ),
                    )
                  : Column(
                      children: catEntries.map((entry) {
                        final pct = totalSpent <= 0
                            ? 0.0
                            : (entry.value.total / totalSpent) * 100.0;
                        final catColor = Color(entry.value.colorValue);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Icon(
                                    CategoryPresets.iconForKey(
                                      entry.value.iconKey,
                                    ),
                                    color: catColor,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${entry.key} (${entry.value.count})',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      CurrencyFormatter.format(
                                        entry.value.total,
                                        symbol: currency,
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: LinearProgressIndicator(
                                  value: (pct / 100.0).clamp(0.0, 1.0),
                                  minHeight: 5,
                                  color: catColor,
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'تفاصيل المصروفات (${expenses.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (expenses.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'عندما يسجّل الفرد أي مصروف من هاتفه المربوط بالكود، سيظهر هنا تلقائياً أول بأول.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...expenses.map((e) {
              final catColor = Color(e.categoryColorValue);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: catColor.withValues(alpha: 0.14),
                      child: Icon(
                        CategoryPresets.iconForKey(e.categoryIconKey),
                        color: catColor,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      e.title.isNotEmpty ? e.title : e.categoryName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${e.categoryName} · ${DatePeriodCalculator.formatShortDate(e.date)} ${DatePeriodCalculator.formatTime(e.date)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            CurrencyFormatter.format(
                              e.amount,
                              symbol: currency,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (canManageCloud || e.memberUid == currentUid)
                          IconButton(
                            key: Key('delete_family_expense_${e.id}'),
                            tooltip: 'حذف من سجل المتابعة',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colors.error,
                            ),
                            onPressed: () => _confirmDeleteExpense(context, e),
                          ),
                      ],
                    ),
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                value,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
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

class _AssignMemberIncomeDialog extends StatefulWidget {
  const _AssignMemberIncomeDialog({
    required this.memberName,
    this.existingIncome,
  });

  final String memberName;
  final FamilyIncomeEntry? existingIncome;

  @override
  State<_AssignMemberIncomeDialog> createState() =>
      _AssignMemberIncomeDialogState();
}

class _AssignMemberIncomeDialogState extends State<_AssignMemberIncomeDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _titleController;
  late IncomeType _type;
  bool _logAsFatherExpense = true;
  String? _errorText;

  bool get _isEditing => widget.existingIncome != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingIncome;
    _amountController = TextEditingController(
      text: existing != null
          ? existing.amount.toStringAsFixed(
              existing.amount % 1 == 0 ? 0 : 2,
            )
          : '',
    );
    _titleController = TextEditingController(text: existing?.title ?? '');
    _type = existing != null
        ? IncomeType.fromKey(existing.typeKey)
        : IncomeType.allowance;
    _logAsFatherExpense = existing == null;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _save() {
    final amount = double.tryParse(
      ArabicNormalizer.normalizeDigits(_amountController.text.trim()),
    );
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'أدخل مبلغاً أكبر من صفر');
      return;
    }
    Navigator.of(context).pop((
      type: _type,
      amount: amount,
      title: _titleController.text.trim(),
      logAsFatherExpense: _isEditing ? false : _logAsFatherExpense,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _isEditing
            ? 'تعديل رصيد ${widget.memberName}'
            : 'إضافة رصيد لـ ${widget.memberName}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <IncomeType>[
                IncomeType.allowance,
                IncomeType.bonus,
                IncomeType.incentive,
                IncomeType.advance,
                IncomeType.extra,
                IncomeType.other,
              ].map((t) {
                return ChoiceChip(
                  key: Key('assign_member_type_${t.key}'),
                  label: Text(t.labelAr),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('assign_member_amount_field'),
                controller: _amountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'المبلغ',
                  errorText: _errorText,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('assign_member_title_field'),
              controller: _titleController,
              decoration: InputDecoration(
                labelText: 'البيان / المصدر (اختياري)',
                hintText: _type == IncomeType.allowance
                    ? 'مثال: مصروف الشهر'
                    : 'مثال: رصيد إضافي / تحويل',
              ),
            ),
            if (!_isEditing) ...<Widget>[
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _logAsFatherExpense,
                onChanged: (v) =>
                    setState(() => _logAsFatherExpense = v ?? true),
                title: const Text(
                  'تسجيله أيضاً ضمن مصروفات الأب',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('confirm_assign_member_income_button'),
          onPressed: _save,
          child: Text(_isEditing ? 'حفظ التعديل' : 'حفظ وإرسال'),
        ),
      ],
    );
  }
}
