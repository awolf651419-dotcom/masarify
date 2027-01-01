import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:masarify/data/models/expense_filter.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/presentation/screens/add_edit_expense_screen.dart';
import 'package:masarify/presentation/widgets/expense_list_tile.dart';
import 'package:masarify/presentation/widgets/filter_bottom_sheet.dart';
import 'package:masarify/presentation/widgets/income_ledger_sheet.dart';
import 'package:masarify/presentation/widgets/period_header.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/debts_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/notification_capture_provider.dart';
import 'package:masarify/state/recurring_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:provider/provider.dart';

/// Main expenses dashboard showing period switcher, hero summary card,
/// quick feature shortcuts, bank notifications review queue, overdue debts,
/// Arabic search & filter controls, recurring dues, category budget alerts,
/// active filter chips, and grouped list.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onOpenRecurring,
    this.onOpenDebts,
    this.onOpenBankNotifications,
  });

  final VoidCallback? onOpenRecurring;
  final VoidCallback? onOpenDebts;
  final VoidCallback? onOpenBankNotifications;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final TextEditingController _searchController;
  bool _autoRecurringScheduled = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: context.read<ExpensesProvider>().filter.searchQuery,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _maybeProcessAutoRecurring(
    RecurringProvider recurringProvider,
    ExpensesProvider expensesProvider,
  ) {
    if (_autoRecurringScheduled || !recurringProvider.isLoaded) return;
    _autoRecurringScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final logged =
          await recurringProvider.processDueAutoItems(expensesProvider);
      if (!mounted || logged <= 0) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            logged == 1
                ? 'تم تسجيل مصروف متكرر تلقائياً'
                : 'تم تسجيل $logged مصروفات متكررة تلقائياً',
          ),
        ),
      );
    });
  }

  Future<void> _openFilterSheet() async {
    final expensesProvider = context.read<ExpensesProvider>();
    final categories = context.read<CategoriesProvider>().allCategories;
    final currency = context.read<SettingsProvider>().currencySymbol;

    final nextFilter = await FilterBottomSheet.show(
      context,
      initialFilter: expensesProvider.filter,
      categories: categories,
      currencySymbol: currency,
    );
    if (nextFilter != null) {
      await expensesProvider.updateFilter(nextFilter);
    }
  }

  Future<void> _openEditExpense(ExpenseModel expense) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEditExpenseScreen(existing: expense),
      ),
    );
  }

  Future<void> _deleteWithUndo(ExpenseModel expense) async {
    final id = expense.id;
    if (id == null) return;
    final provider = context.read<ExpensesProvider>();
    final familyProvider = context.read<FamilyProvider>();
    final categoriesProvider = context.read<CategoriesProvider>();
    final settings = context.read<SettingsProvider>();
    await provider.deleteExpense(id);
    if (familyProvider.isLinkedToFamily) {
      await familyProvider.deleteExpenseFromFamily(expense);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('تم حذف المصروف'),
          action: SnackBarAction(
            label: 'تراجع',
            onPressed: () async {
              await provider.restoreExpense(expense);
              final cat = categoriesProvider.categoryById(expense.categoryId);
              if (cat != null && familyProvider.isLinkedToFamily) {
                await familyProvider.syncExpenseToFamily(
                  expense: expense,
                  category: cat,
                  memberName: settings.userDisplayName,
                  role: settings.familyRole,
                );
              }
            },
          ),
        ),
      );
  }

  Future<void> _approveCapturedQuick(CapturedNotificationModel item) async {
    final capture = context.read<NotificationCaptureProvider>();
    if (item.kind == CapturedTransactionKind.income) {
      await capture.approveAsIncome(item, context.read<IncomesProvider>());
    } else {
      await capture.approveAsExpense(item, context.read<ExpensesProvider>());
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          item.kind == CapturedTransactionKind.income
              ? 'تم تسجيل الدخل من الإشعار'
              : 'تم تسجيل المصروف من الإشعار',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expensesProvider = context.watch<ExpensesProvider>();
    final incomesProvider = context.watch<IncomesProvider>();
    final familyProvider = context.watch<FamilyProvider>();
    final categoriesProvider = context.watch<CategoriesProvider>();
    final recurringProvider = context.watch<RecurringProvider>();
    final debtsProvider = context.watch<DebtsProvider>();
    final captureProvider = context.watch<NotificationCaptureProvider>();
    final settings = context.watch<SettingsProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final filter = expensesProvider.filter;

    _maybeProcessAutoRecurring(recurringProvider, expensesProvider);

    final isReceivingFromFamily =
        !settings.familyRole.isFather || familyProvider.isLinkedMember;
    final isFather = !isReceivingFromFamily;
    final receivedFromFather = isReceivingFromFamily
        ? familyProvider.totalReceivedInRange(expensesProvider.currentRange)
        : 0.0;
    final totalIncome = incomesProvider.totalIncome + receivedFromFather;
    final budget = BudgetCalculator.compute(
      totalIncome: totalIncome,
      totalSpent: expensesProvider.totalAmount,
      range: expensesProvider.currentRange,
    );

    final manualDue = recurringProvider.pendingManualDueItems;
    final pendingNotifs = captureProvider.pendingItems;
    final overdueDebtsCount = debtsProvider.overdueCount;
    final activeDebtsCount = debtsProvider.activeDebts.length;
    final budgetAlerts = BudgetCalculator.evaluateCategoryBudgets(
      categoriesProvider.activeCategories,
      expensesProvider.spentByCategoryId,
    )
        .where(
          (a) =>
              a.status == CategoryBudgetStatus.warning80 ||
              a.status == CategoryBudgetStatus.exceeded100,
        )
        .toList(growable: false);

    if (_searchController.text != filter.searchQuery &&
        filter.searchQuery.isEmpty) {
      _searchController.clear();
    }

    final grouped = expensesProvider.groupedByDay;
    final dayEntries = grouped.entries.toList();

    return RefreshIndicator(
      onRefresh: () async {
        await categoriesProvider.load();
        await expensesProvider.loadExpenses();
        await incomesProvider.load();
        await recurringProvider.load();
        await debtsProvider.load();
        await captureProvider.refreshPermissionAndSync(
          categoriesProvider.activeCategories,
          syncQueue: settings.bankNotificationCaptureEnabled,
        );
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const PeriodHeader(),
                  const SizedBox(height: 12),
                  _HeroSummaryCard(
                    total: expensesProvider.totalAmount,
                    count: expensesProvider.transactionCount,
                    averagePerDay: expensesProvider.averagePerDay,
                    currencySymbol: settings.currencySymbol,
                    isDark: isDark,
                    hasActiveFilter: filter.hasAnyCriteria,
                    isFather: isFather,
                    receivedFromFather: receivedFromFather,
                    manualIncome: incomesProvider.totalIncome,
                    budget: budget,
                    onManageIncome: () => IncomeLedgerSheet.show(context),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        ActionChip(
                          key: const Key('home_quick_debts'),
                          avatar: Icon(
                            Icons.handshake_outlined,
                            size: 17,
                            color: overdueDebtsCount > 0
                                ? colors.error
                                : colors.primary,
                          ),
                          label: Text(
                            activeDebtsCount > 0
                                ? 'دفتر الديون ($activeDebtsCount)'
                                : 'دفتر الديون',
                          ),
                          onPressed: widget.onOpenDebts,
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          key: const Key('home_quick_bank_notifs'),
                          avatar: Icon(
                            Icons.notifications_active_outlined,
                            size: 17,
                            color: pendingNotifs.isNotEmpty
                                ? const Color(0xFFD97706)
                                : colors.primary,
                          ),
                          label: Text(
                            pendingNotifs.isNotEmpty
                                ? 'إشعارات البنوك (${pendingNotifs.length})'
                                : 'إشعارات البنوك',
                          ),
                          onPressed: widget.onOpenBankNotifications,
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          key: const Key('home_quick_recurring'),
                          avatar: Icon(
                            Icons.repeat_rounded,
                            size: 17,
                            color: manualDue.isNotEmpty
                                ? const Color(0xFFD97706)
                                : colors.primary,
                          ),
                          label: Text(
                            manualDue.isNotEmpty
                                ? 'المتكررة (${manualDue.length})'
                                : 'المتكررة',
                          ),
                          onPressed: widget.onOpenRecurring,
                        ),
                      ],
                    ),
                  ),
                  if (pendingNotifs.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Card(
                      key: const Key('captured_notifications_card'),
                      color: colors.primary.withValues(alpha: 0.08),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  Icons.mark_email_unread_rounded,
                                  color: colors.primary,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'إشعارات بنكية ومحافظ مقترحة (${pendingNotifs.length})',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: widget.onOpenBankNotifications,
                                  child: const Text('عرض الكل'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ...pendingNotifs.take(3).map((item) {
                              final isIncome =
                                  item.kind == CapturedTransactionKind.income;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            item.suggestedTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '${item.sourceLabel} · ${isIncome ? "دخل" : "مصروف"} · ${CurrencyFormatter.format(item.amount, symbol: settings.currencySymbol)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      key: Key(
                                        'home_dismiss_notif_${item.id}',
                                      ),
                                      onPressed: item.id == null
                                          ? null
                                          : () => captureProvider
                                              .dismissItem(item.id!),
                                      child: const Text('تجاهل'),
                                    ),
                                    FilledButton.tonal(
                                      key: Key(
                                        'home_approve_notif_${item.id}',
                                      ),
                                      onPressed: () =>
                                          _approveCapturedQuick(item),
                                      child: const Text('تسجيل'),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (overdueDebtsCount > 0) ...<Widget>[
                    const SizedBox(height: 10),
                    Card(
                      key: const Key('home_overdue_debts_card'),
                      color: colors.error.withValues(alpha: 0.10),
                      child: ListTile(
                        leading: Icon(
                          Icons.alarm_rounded,
                          color: colors.error,
                        ),
                        title: Text(
                          overdueDebtsCount == 1
                              ? 'يوجد دين واحد متأخر عن موعد سداده'
                              : 'يوجد $overdueDebtsCount ديون متأخرة عن موعد سدادها',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: widget.onOpenDebts,
                      ),
                    ),
                  ],
                  if (manualDue.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Card(
                      key: const Key('due_recurring_card'),
                      color: const Color(0xFFD97706).withValues(alpha: 0.10),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                const Icon(
                                  Icons.repeat_rounded,
                                  color: Color(0xFFD97706),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'مصاريف متكررة مستحقة (${manualDue.length})',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ...manualDue.map((item) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '${CurrencyFormatter.format(item.amount, symbol: settings.currencySymbol)} · ${DatePeriodCalculator.formatShortDate(item.nextDueDate)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => recurringProvider
                                          .skipDueOccurrence(item),
                                      child: const Text('تخطي'),
                                    ),
                                    FilledButton.tonal(
                                      key: Key(
                                        'confirm_due_recurring_${item.id}',
                                      ),
                                      onPressed: () =>
                                          recurringProvider.confirmManualDue(
                                        item,
                                        expensesProvider,
                                      ),
                                      child: const Text('تسجيل'),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (budgetAlerts.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Card(
                      key: const Key('category_budget_alerts_card'),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  Icons.warning_amber_rounded,
                                  color: budgetAlerts.any(
                                    (a) =>
                                        a.status ==
                                        CategoryBudgetStatus.exceeded100,
                                  )
                                      ? colors.error
                                      : const Color(0xFFD97706),
                                  size: 19,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'تنبيهات ميزانيات الأقسام',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ...budgetAlerts.map((alert) {
                              final isExceeded = alert.status ==
                                  CategoryBudgetStatus.exceeded100;
                              final accent = isExceeded
                                  ? colors.error
                                  : const Color(0xFFD97706);
                              return InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: alert.category.id == null
                                    ? null
                                    : () => expensesProvider
                                        .filterByCategory(alert.category.id!),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: Text(
                                              '${alert.category.name} (${alert.status.labelAr})',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelMedium
                                                  ?.copyWith(
                                                color: accent,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${alert.percent.toStringAsFixed(0)}%',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: accent,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: (alert.percent / 100.0)
                                              .clamp(0.0, 1.0),
                                          minHeight: 5,
                                          color: accent,
                                          backgroundColor:
                                              colors.surfaceContainerHighest,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${CurrencyFormatter.format(alert.spent, symbol: settings.currencySymbol)} / ${CurrencyFormatter.format(alert.budget, symbol: settings.currencySymbol)}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          key: const Key('search_expenses_field'),
                          controller: _searchController,
                          onChanged: (value) =>
                              expensesProvider.setSearchQuery(value),
                          decoration: InputDecoration(
                            hintText: 'ابحث في المصروفات أو الأقسام...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: filter.searchQuery.isNotEmpty
                                ? IconButton(
                                    tooltip: 'مسح البحث',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _searchController.clear();
                                      expensesProvider.setSearchQuery('');
                                    },
                                  )
                                : null,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 48,
                        width: 48,
                        child: Material(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            key: const Key('open_recurring_from_home_button'),
                            borderRadius: BorderRadius.circular(14),
                            onTap: widget.onOpenRecurring,
                            child: Tooltip(
                              message: 'المصاريف المتكررة',
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border:
                                      Border.all(color: colors.outlineVariant),
                                ),
                                child: Icon(
                                  Icons.repeat_rounded,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Badge(
                        isLabelVisible: filter.activeFilterCount > 0,
                        label: Text('${filter.activeFilterCount}'),
                        child: SizedBox(
                          height: 48,
                          width: 48,
                          child: Material(
                            color: filter.hasActiveFilters
                                ? colors.primary
                                : colors.surface,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              key: const Key('open_filters_button'),
                              borderRadius: BorderRadius.circular(14),
                              onTap: _openFilterSheet,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: filter.hasActiveFilters
                                        ? colors.primary
                                        : colors.outlineVariant,
                                  ),
                                ),
                                child: Icon(
                                  Icons.tune_rounded,
                                  color: filter.hasActiveFilters
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (filter.hasActiveFilters) ...<Widget>[
                    const SizedBox(height: 10),
                    _ActiveFiltersBar(
                      filter: filter,
                      categoriesProvider: categoriesProvider,
                      currencySymbol: settings.currencySymbol,
                      onClearAll: () {
                        expensesProvider.clearFilters(keepSearch: true);
                      },
                      onRemoveCategory: (id) =>
                          expensesProvider.toggleCategoryFilter(id),
                      onRemoveAmount: () => expensesProvider.updateFilter(
                        filter.copyWith(
                          clearMinAmount: true,
                          clearMaxAmount: true,
                        ),
                      ),
                      onRemoveDateRange: () => expensesProvider.updateFilter(
                        filter.copyWith(
                          clearCustomStartDate: true,
                          clearCustomEndDate: true,
                        ),
                      ),
                      onResetSort: () => expensesProvider.updateFilter(
                        filter.copyWith(sort: ExpenseSort.newest),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (expensesProvider.isLoading && expensesProvider.expenses.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (dayEntries.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyExpensesState(
                hasCriteria: filter.hasAnyCriteria,
                onClearFilters: () {
                  _searchController.clear();
                  expensesProvider.clearFilters(keepSearch: false);
                },
              ),
            )
          else if (filter.sort == ExpenseSort.highestAmount ||
              filter.sort == ExpenseSort.lowestAmount)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              sliver: SliverList.separated(
                itemCount: expensesProvider.expenses.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final expense = expensesProvider.expenses[index];
                  return ExpenseListTile(
                    expense: expense,
                    category: categoriesProvider.categoryById(expense.categoryId),
                    currencySymbol: settings.currencySymbol,
                    onTap: () => _openEditExpense(expense),
                    onDelete: () => _deleteWithUndo(expense),
                  );
                },
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              sliver: SliverList.builder(
                itemCount: dayEntries.length,
                itemBuilder: (context, groupIndex) {
                  final entry = dayEntries[groupIndex];
                  final dayTotal = entry.value.fold<double>(
                    0.0,
                    (sum, e) => sum + e.amount,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  DatePeriodCalculator.formatDayHeader(
                                    entry.key,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  CurrencyFormatter.format(
                                    dayTotal,
                                    symbol: settings.currencySymbol,
                                  ),
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ...entry.value.map(
                          (expense) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ExpenseListTile(
                              expense: expense,
                              category: categoriesProvider
                                  .categoryById(expense.categoryId),
                              currencySymbol: settings.currencySymbol,
                              onTap: () => _openEditExpense(expense),
                              onDelete: () => _deleteWithUndo(expense),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroSummaryCard extends StatelessWidget {
  const _HeroSummaryCard({
    required this.total,
    required this.count,
    required this.averagePerDay,
    required this.currencySymbol,
    required this.isDark,
    required this.hasActiveFilter,
    required this.isFather,
    required this.receivedFromFather,
    required this.manualIncome,
    required this.budget,
    required this.onManageIncome,
  });

  final double total;
  final int count;
  final double averagePerDay;
  final String currencySymbol;
  final bool isDark;
  final bool hasActiveFilter;
  final bool isFather;
  final double receivedFromFather;
  final double manualIncome;
  final BudgetSummary budget;
  final VoidCallback onManageIncome;

  @override
  Widget build(BuildContext context) {
    final gradient = isDark
        ? const LinearGradient(
            colors: <Color>[Color(0xFF0F3D3E), Color(0xFF115E59)],
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
          )
        : const LinearGradient(
            colors: <Color>[Color(0xFF0D9488), Color(0xFF0F766E)],
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
          );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDark
            ? null
            : <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF0D9488).withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  hasActiveFilter ? 'إجمالي النتائج المصفاة' : 'إجمالي المصروفات',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    color: Color(0xFFCCFBF1),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$count عملية',
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                CurrencyFormatter.format(total, symbol: currencySymbol),
                key: const Key('hero_total_amount'),
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (budget.hasBudget) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${isFather ? "الراتب/الرصيد" : "المصروف/الرصيد"}: ${CurrencyFormatter.format(budget.totalIncome, symbol: currencySymbol)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            color: Color(0xFFCCFBF1),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'المتبقي: ${CurrencyFormatter.format(budget.remainingBalance, symbol: currencySymbol)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            color: budget.isOverBudget
                                ? const Color(0xFFFECACA)
                                : const Color(0xFFBBF7D0),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (budget.spentPercentage / 100.0).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      color: budget.isOverBudget
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFF5EEAD4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'صُرف ${budget.spentPercentage.toStringAsFixed(0)}% مقابل ${budget.daysElapsedPercentage.toStringAsFixed(0)}% من الأيام (يوم ${budget.elapsedDays} من ${budget.totalDays}) · المتاح يومياً: ${CurrencyFormatter.format(budget.dailyRemainingAllowance, symbol: currencySymbol)}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (receivedFromFather > 0) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      manualIncome > 0
                          ? 'من الأب: ${CurrencyFormatter.format(receivedFromFather, symbol: currencySymbol)} · مصادر أخرى: ${CurrencyFormatter.format(manualIncome, symbol: currencySymbol)}'
                          : 'مرسل من حساب الأب: ${CurrencyFormatter.format(receivedFromFather, symbol: currencySymbol)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        color: Color(0xFFCCFBF1),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.trending_up_rounded,
                        color: Color(0xFF99F6E4),
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      const Flexible(
                        child: Text(
                          'المتوسط:',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            color: Color(0xFFCCFBF1),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              CurrencyFormatter.format(
                                averagePerDay,
                                symbol: currencySymbol,
                              ),
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: Colors.white.withValues(alpha: 0.20),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: const Key('open_income_ledger_button'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: onManageIncome,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.add_card_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isFather ? 'راتب / رصيد' : 'مصروف / رصيد',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActiveFiltersBar extends StatelessWidget {
  const _ActiveFiltersBar({
    required this.filter,
    required this.categoriesProvider,
    required this.currencySymbol,
    required this.onClearAll,
    required this.onRemoveCategory,
    required this.onRemoveAmount,
    required this.onRemoveDateRange,
    required this.onResetSort,
  });

  final ExpenseFilter filter;
  final CategoriesProvider categoriesProvider;
  final String currencySymbol;
  final VoidCallback onClearAll;
  final ValueChanged<int> onRemoveCategory;
  final VoidCallback onRemoveAmount;
  final VoidCallback onRemoveDateRange;
  final VoidCallback onResetSort;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    for (final catId in filter.categoryIds) {
      final cat = categoriesProvider.categoryById(catId);
      if (cat != null) {
        chips.add(
          InputChip(
            avatar: Icon(cat.icon, size: 16, color: cat.color),
            label: Text(cat.name),
            onDeleted: () => onRemoveCategory(catId),
          ),
        );
      }
    }

    if (filter.minAmount != null || filter.maxAmount != null) {
      final minLabel = filter.minAmount != null
          ? CurrencyFormatter.formatNumber(filter.minAmount!)
          : '0';
      final maxLabel = filter.maxAmount != null
          ? CurrencyFormatter.formatNumber(filter.maxAmount!)
          : '∞';
      chips.add(
        InputChip(
          label: Text('$minLabel – $maxLabel $currencySymbol'),
          onDeleted: onRemoveAmount,
        ),
      );
    }

    if (filter.hasCustomDateRange) {
      chips.add(
        InputChip(
          avatar: const Icon(Icons.date_range_rounded, size: 16),
          label: const Text('تاريخ مخصص'),
          onDeleted: onRemoveDateRange,
        ),
      );
    }

    if (filter.sort != ExpenseSort.newest) {
      chips.add(
        InputChip(
          avatar: const Icon(Icons.sort_rounded, size: 16),
          label: Text(filter.sort.labelAr),
          onDeleted: onResetSort,
        ),
      );
    }

    chips.add(
      TextButton(
        onPressed: onClearAll,
        child: const Text('مسح الكل'),
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: chips
            .map((chip) => Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: chip,
                ))
            .toList(),
      ),
    );
  }
}

class _EmptyExpensesState extends StatelessWidget {
  const _EmptyExpensesState({
    required this.hasCriteria,
    required this.onClearFilters,
  });

  final bool hasCriteria;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasCriteria
                    ? Icons.search_off_rounded
                    : Icons.receipt_long_rounded,
                size: 36,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              hasCriteria
                  ? 'لا توجد مصروفات مطابقة للبحث أو الفلتر'
                  : 'لا توجد مصروفات مسجلة في هذه الفترة',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasCriteria
                  ? 'جرّب تعديل كلمات البحث أو مسح الفلاتر النشطة'
                  : 'اضغط على زر "إضافة مصروف" بالأسفل لتسجيل أول مصروف لك',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (hasCriteria) ...<Widget>[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onClearFilters,
                icon: const Icon(Icons.filter_alt_off_rounded),
                label: const Text('مسح البحث والفلاتر'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
