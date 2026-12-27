import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:masarify/core/constants/asset_units.dart';
import 'package:masarify/core/constants/category_presets.dart';
import 'package:masarify/core/export/balance_report_exporter.dart';
import 'package:masarify/core/export/export_platform_bridge.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/balance_analytics.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:masarify/presentation/screens/add_edit_expense_screen.dart';
import 'package:masarify/presentation/widgets/balance_account_editor_sheet.dart';
import 'package:masarify/presentation/widgets/balance_line_chart.dart';
import 'package:masarify/presentation/widgets/balance_week_compare_chart.dart';
import 'package:masarify/state/balance_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Full Daily Balance screen featuring 3 sub-tabs:
/// 1. Record Today (`تسجيل اليوم`) with live credit-card debt & net total.
/// 2. Charts & Analysis (`المخططات`) with dynamic month filters and same-week
///    cross-month comparisons.
/// 3. Manage Accounts (`الأقسام`) with add, edit, reorder, archive & delete.
class DailyBalanceScreen extends StatefulWidget {
  const DailyBalanceScreen({super.key});

  @override
  State<DailyBalanceScreen> createState() => _DailyBalanceScreenState();
}

class _DailyBalanceScreenState extends State<DailyBalanceScreen> {
  int _subTab = 0;

  // Controllers mapped by account id so live typing stays snappy and smooth.
  final Map<int, TextEditingController> _amountControllers =
      <int, TextEditingController>{};
  final Map<int, TextEditingController> _limitControllers =
      <int, TextEditingController>{};
  final Map<int, bool> _negativeFlags = <int, bool>{};
  final TextEditingController _noteController = TextEditingController();

  String? _loadedDateKey;
  int _loadedAccountsSignature = 0;
  bool _hadSnapshotOnLoad = false;

  // Reconciliation cache keyed by interval + current provider totals.
  String? _reconcileCacheKey;
  double _reconcileLoggedExpenses = 0.0;
  double _reconcileLoggedIncomes = 0.0;
  bool _reconcileHasResult = false;
  bool _reconcileLoading = false;

  // Tracks which unsaved date+account pairs were already auto-prefilled from Family.
  final Set<String> _autoPrefilledFamilyKeys = <String>{};

  @override
  void dispose() {
    for (final c in _amountControllers.values) {
      c.dispose();
    }
    for (final c in _limitControllers.values) {
      c.dispose();
    }
    _noteController.dispose();
    super.dispose();
  }

  String _formatPlain(double value) {
    final abs = value.abs();
    if (abs == 0) return '';
    if (abs == abs.truncateToDouble()) return abs.toInt().toString();
    return abs.toStringAsFixed(2);
  }

  double _parseAmount(String raw) {
    final normalized = ArabicNormalizer.normalizeDigits(raw.trim())
        .replaceAll(',', '')
        .replaceAll('٫', '.')
        .replaceAll('−', '-');
    return double.tryParse(normalized) ?? 0.0;
  }

  int _signatureFor(List<BalanceAccount> accounts) {
    return Object.hashAll(
      accounts.map(
        (a) => Object.hash(
          a.id,
          a.creditLimit,
          a.kind,
          a.autoSyncFamilyAllowance,
          a.dueDay,
          a.statementDay,
          a.targetAmount,
          a.investedCapital,
          a.unitCode,
          a.unitRate,
        ),
      ),
    );
  }

  void _syncControllersIfNeeded(BalanceProvider provider) {
    final dateKey = provider.selectedDateKey;
    final accounts = provider.activeAccounts;
    final snapshot = provider.snapshotForDateKey(dateKey);
    final sig = _signatureFor(accounts);
    final hasSnapNow = snapshot != null;

    if (_loadedDateKey == dateKey &&
        _loadedAccountsSignature == sig &&
        _hadSnapshotOnLoad == hasSnapNow) {
      return;
    }

    _loadedDateKey = dateKey;
    _loadedAccountsSignature = sig;
    _hadSnapshotOnLoad = hasSnapNow;

    _populateFromSnapshot(accounts, snapshot);
  }

  void _populateFromSnapshot(
    List<BalanceAccount> accounts,
    DailyBalanceSnapshot? snapshot, {
    bool copyNote = true,
  }) {
    final validIds = accounts.map((a) => a.id).whereType<int>().toSet();
    final staleAmount =
        _amountControllers.keys.where((k) => !validIds.contains(k)).toList();
    for (final k in staleAmount) {
      _amountControllers.remove(k)?.dispose();
      _limitControllers.remove(k)?.dispose();
      _negativeFlags.remove(k);
    }

    for (final acc in accounts) {
      final id = acc.id;
      if (id == null) continue;
      final entry = snapshot?.entryForAccount(id);
      final amountCtrl =
          _amountControllers.putIfAbsent(id, TextEditingController.new);

      if (entry != null) {
        final displayVal = acc.isForeignOrGold
            ? (entry.unitQuantity ??
                (entry.unitRateSnapshot > 0
                    ? entry.amount / entry.unitRateSnapshot
                    : entry.amount))
            : entry.amount;
        final isNeg = acc.allowsNegative && displayVal < 0;
        _negativeFlags[id] = isNeg;
        amountCtrl.text = _formatPlain(displayVal);
      } else {
        _negativeFlags[id] = false;
        amountCtrl.text = '';
      }

      if (acc.isCreditCard) {
        final limitCtrl =
            _limitControllers.putIfAbsent(id, TextEditingController.new);
        final limitVal = (entry != null && entry.creditLimitSnapshot > 0)
            ? entry.creditLimitSnapshot
            : acc.creditLimit;
        limitCtrl.text = limitVal > 0 ? _formatPlain(limitVal) : '';
      }
    }

    if (copyNote) {
      _noteController.text = snapshot?.note ?? '';
    }
  }

  void _refreshReconciliationIfNeeded(
    BalanceProvider provider,
    DailyBalanceSnapshot? prevSnap,
    ExpensesProvider expensesProvider,
    IncomesProvider incomesProvider, {
    bool force = false,
  }) {
    if (prevSnap == null) {
      _reconcileCacheKey = null;
      _reconcileHasResult = false;
      return;
    }
    final cacheKey =
        '${prevSnap.dateKey}->${provider.selectedDateKey}:${expensesProvider.totalAmount.toStringAsFixed(2)}:${incomesProvider.totalIncome.toStringAsFixed(2)}';
    if (!force && (_reconcileCacheKey == cacheKey || _reconcileLoading)) {
      return;
    }
    _reconcileCacheKey = cacheKey;
    _reconcileLoading = true;
    final prevEnd = DateTime(
      prevSnap.date.year,
      prevSnap.date.month,
      prevSnap.date.day + 1,
    );
    final currentEnd = DateTime(
      provider.selectedDate.year,
      provider.selectedDate.month,
      provider.selectedDate.day + 1,
    );
    Future.microtask(() async {
      final expTotal = await expensesProvider.totalExpensesBetween(
        prevEnd,
        currentEnd,
      );
      final incTotal = await incomesProvider.totalIncomesBetween(
        prevEnd,
        currentEnd,
      );
      if (!mounted || _reconcileCacheKey != cacheKey) return;
      setState(() {
        _reconcileLoggedExpenses = expTotal;
        _reconcileLoggedIncomes = incTotal;
        _reconcileHasResult = true;
        _reconcileLoading = false;
      });
    });
  }

  void _maybeAutoPrefillFamilyAllowance(
    BalanceProvider provider,
    BalanceAccount acc,
    double familyRemaining,
    bool hasSavedToday,
  ) {
    final id = acc.id;
    if (hasSavedToday || !acc.autoSyncFamilyAllowance || id == null) return;
    if (familyRemaining <= 0) return;
    final key = '${provider.selectedDateKey}:$id';
    if (_autoPrefilledFamilyKeys.contains(key)) return;
    final ctrl = _amountControllers[id];
    if (ctrl == null || ctrl.text.trim().isNotEmpty) {
      _autoPrefilledFamilyKeys.add(key);
      return;
    }
    _autoPrefilledFamilyKeys.add(key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ctrl.text.trim().isEmpty) {
        setState(() {
          ctrl.text = _formatPlain(familyRemaining);
        });
      }
    });
  }

  ({
    Map<int, double> amounts,
    Map<int, double> limits,
    Map<int, double> unitQuantities,
    Map<int, double> unitRates,
    double totalWithoutCard,
    double totalCardDebt,
    double finalNet,
  }) _computeLiveTotals(
    List<BalanceAccount> accounts,
    Map<String, double> globalRates,
  ) {
    final amounts = <int, double>{};
    final limits = <int, double>{};
    final unitQuantities = <int, double>{};
    final unitRates = <int, double>{};
    double withoutCard = 0.0;
    double cardDebt = 0.0;

    for (final acc in accounts) {
      final id = acc.id;
      if (id == null) continue;
      final rawQty = _parseAmount(_amountControllers[id]?.text ?? '');
      final signedQty = acc.allowsNegative
          ? ((_negativeFlags[id] == true && rawQty > 0) ? -rawQty : rawQty)
          : rawQty;

      final double baseAmount;
      if (acc.isForeignOrGold) {
        final rate = AssetUnits.effectiveRate(
          acc.unitCode,
          globalRates,
          fallbackRate: acc.unitRate,
        );
        unitQuantities[id] = signedQty;
        unitRates[id] = rate;
        baseAmount = signedQty * rate;
      } else {
        baseAmount = signedQty;
      }
      amounts[id] = baseAmount;

      if (acc.isCreditCard) {
        final limitText = _limitControllers[id]?.text ?? '';
        final limit = limitText.trim().isNotEmpty
            ? math.max(0.0, _parseAmount(limitText))
            : acc.creditLimit;
        limits[id] = limit;
        if (limit > 0) {
          cardDebt += math.max(0.0, limit - baseAmount);
        }
      } else {
        withoutCard += baseAmount;
      }
    }

    return (
      amounts: amounts,
      limits: limits,
      unitQuantities: unitQuantities,
      unitRates: unitRates,
      totalWithoutCard: withoutCard,
      totalCardDebt: cardDebt,
      finalNet: withoutCard - cardDebt,
    );
  }

  Future<void> _openAssetRatesSheet(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AssetRatesSheet(initialRates: settings.assetRates),
    );
  }

  Future<void> _pickDate(BuildContext context, BalanceProvider provider) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: provider.selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'اختر يوم تسجيل الرصيد',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
    );
    if (picked != null && context.mounted) {
      provider.setSelectedDate(picked);
    }
  }

  Future<void> _copyPreviousDay(
    BuildContext context,
    BalanceProvider provider,
  ) async {
    final prev = provider.previousSnapshotBefore(provider.selectedDateKey);
    if (prev == null) return;
    setState(() {
      _populateFromSnapshot(provider.activeAccounts, prev, copyNote: false);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم نسخ أرصدة يوم ${DatePeriodCalculator.formatShortDate(prev.date)} (عدّل الأرقام ثم اضغط حفظ)',
        ),
      ),
    );
  }

  Future<void> _saveToday(
    BuildContext context,
    BalanceProvider provider,
  ) async {
    final globalRates = context.read<SettingsProvider>().assetRates;
    final live = _computeLiveTotals(provider.activeAccounts, globalRates);
    await provider.saveDailyBalance(
      date: provider.selectedDate,
      amountsByAccountId: live.amounts,
      creditLimitsByAccountId: live.limits,
      unitQuantitiesByAccountId: live.unitQuantities,
      unitRatesByAccountId: live.unitRates,
      note: _noteController.text,
    );
    if (!context.mounted) return;
    _loadedDateKey = null; // Force clean reload from persisted snapshot
    _reconcileCacheKey = null;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ الرصيد اليومي بنجاح')),
    );
  }

  Future<void> _openQuickReconcileExpense(
    BuildContext context,
    BalanceProvider provider,
    DailyBalanceSnapshot? prevSnap,
    double missingAmount,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddEditExpenseScreen(
          initialAmount: missingAmount,
          initialTitle: 'فرق جرد يومي',
        ),
      ),
    );
    if (!context.mounted) return;
    _refreshReconciliationIfNeeded(
      provider,
      prevSnap,
      context.read<ExpensesProvider>(),
      context.read<IncomesProvider>(),
      force: true,
    );
  }

  Future<void> _showExportReportSheet(
    BuildContext context,
    BalanceProvider provider,
    String currency,
  ) async {
    final exportBridge = context.read<ExportPlatformBridge>();
    final periodLabel = switch (provider.rangePreset) {
      BalanceRangePreset.singleMonth => provider.activeMonth.labelAr,
      _ => provider.rangePreset.labelAr,
    };
    final snapshots = provider.filteredSnapshots.isNotEmpty
        ? provider.filteredSnapshots
        : provider.snapshots;
    final obligations = BalanceAnalytics.computeUpcomingObligations(
      provider.allAccounts,
      provider.latestSnapshot,
    );
    final fileName =
        'masarify_balance_${provider.activeMonth.year}_${provider.activeMonth.month.toString().padLeft(2, '0')}.csv';

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'تصدير تقرير الرصيد اليومي',
              style: Theme.of(sheetCtx).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'الفترة: $periodLabel · عدد الأيام: ${snapshots.length}',
              style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(sheetCtx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 14),
            ListTile(
              key: const Key('export_csv_button'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.table_chart_rounded,
                  color: Color(0xFF16A34A)),
              title: const Text(
                'تصدير Excel (CSV)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('مشاركة ملف متوافق مع Excel باللغة العربية'),
              onTap: () async {
                Navigator.of(sheetCtx).pop();
                final csv = BalanceReportExporter.buildCsv(
                  provider.allAccounts,
                  snapshots,
                  periodLabel: periodLabel,
                  currencySymbol: currency,
                );
                final ok = await exportBridge.shareTextFile(
                  fileName: fileName,
                  mimeType: 'text/csv',
                  content: csv,
                );
                if (!context.mounted) return;
                if (!ok) {
                  await Clipboard.setData(ClipboardData(text: csv));
                }
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'تم تجهيز ملف CSV للمشاركة بنجاح'
                          : 'تم نسخ التقرير (CSV) إلى الحافظة',
                    ),
                  ),
                );
              },
            ),
            ListTile(
              key: const Key('export_pdf_button'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.picture_as_pdf_rounded,
                  color: Color(0xFFDC2626)),
              title: const Text(
                'طباعة / حفظ كـ PDF',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('تقرير عربي منسق يشمل الجدول والالتزامات'),
              onTap: () async {
                Navigator.of(sheetCtx).pop();
                final html = BalanceReportExporter.buildPrintableHtml(
                  provider.allAccounts,
                  snapshots,
                  periodLabel: periodLabel,
                  currencySymbol: currency,
                  insights: provider.periodInsights,
                  obligations: obligations,
                );
                final ok = await exportBridge.printHtmlToPdf(
                  jobName: 'تقرير الرصيد اليومي - $periodLabel',
                  htmlContent: html,
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'تم فتح معاينة الطباعة والحفظ كـ PDF'
                          : 'ميزة الطباعة غير متاحة على هذه المنصة',
                    ),
                  ),
                );
              },
            ),
            ListTile(
              key: const Key('copy_csv_button'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.copy_rounded, color: Color(0xFF2563EB)),
              title: const Text(
                'نسخ التقرير (CSV)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('نسخ النص مباشرة إلى الحافظة'),
              onTap: () async {
                Navigator.of(sheetCtx).pop();
                final csv = BalanceReportExporter.buildCsv(
                  provider.allAccounts,
                  snapshots,
                  periodLabel: periodLabel,
                  currencySymbol: currency,
                );
                await Clipboard.setData(ClipboardData(text: csv));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم نسخ التقرير (CSV) إلى الحافظة'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addAccount(
    BuildContext context,
    BalanceProvider provider,
  ) async {
    final res = await BalanceAccountEditorSheet.show(context);
    if (res == null || !context.mounted) return;
    await provider.addAccount(
      name: res.name,
      kind: res.kind,
      iconKey: res.iconKey,
      colorValue: res.colorValue,
      creditLimit: res.creditLimit,
      autoSyncFamilyAllowance: res.autoSyncFamilyAllowance,
      statementDay: res.statementDay,
      dueDay: res.dueDay,
      monthlyInstallment: res.monthlyInstallment,
      targetAmount: res.targetAmount,
      targetDate: res.targetDate,
      investedCapital: res.investedCapital,
      unitCode: res.unitCode,
      unitRate: res.unitRate,
    );
  }

  Future<void> _editAccount(
    BuildContext context,
    BalanceProvider provider,
    BalanceAccount account,
  ) async {
    final res = await BalanceAccountEditorSheet.show(context, existing: account);
    if (res == null || !context.mounted) return;
    await provider.updateAccount(
      account.copyWith(
        name: res.name,
        kind: res.kind,
        iconKey: res.iconKey,
        colorValue: res.colorValue,
        creditLimit: res.creditLimit,
        autoSyncFamilyAllowance: res.autoSyncFamilyAllowance,
        statementDay: res.statementDay,
        clearStatementDay: res.statementDay == null,
        dueDay: res.dueDay,
        clearDueDay: res.dueDay == null,
        monthlyInstallment: res.monthlyInstallment,
        targetAmount: res.targetAmount,
        targetDate: res.targetDate,
        clearTargetDate: res.targetDate == null,
        investedCapital: res.investedCapital,
        unitCode: res.unitCode,
        unitRate: res.unitRate,
      ),
    );
  }

  Future<void> _handleDeleteAccount(
    BuildContext context,
    BalanceProvider provider,
    BalanceAccount account,
  ) async {
    final id = account.id;
    if (id == null) return;
    if (provider.activeAccounts.length <= 1 && !account.isArchived) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب الإبقاء على قسم رصيد واحد نشط على الأقل'),
        ),
      );
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('إدارة "${account.name}"'),
        content: const Text(
          'يمكنك أرشفة القسم لإخفائه من التسجيل اليومي، أو حذفه نهائياً مع الاحتفاظ بأرصدته التاريخية في المخططات السابقة.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('إلغاء'),
          ),
          if (!account.isArchived)
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop('archive'),
              child: const Text('أرشفة'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop('delete'),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (action == 'archive') {
      await provider.archiveAccount(id, archived: true);
    } else if (action == 'delete') {
      await provider.deleteAccount(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BalanceProvider>();
    final settings = context.watch<SettingsProvider>();
    final currency = settings.currencySymbol;
    _syncControllersIfNeeded(provider);

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const <ButtonSegment<int>>[
                ButtonSegment<int>(
                  value: 0,
                  label: Text(
                    'تسجيل اليوم',
                    key: Key('balance_subtab_record'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<int>(
                  value: 1,
                  label: Text(
                    'المخططات',
                    key: Key('balance_subtab_charts'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<int>(
                  value: 2,
                  label: Text(
                    'الأقسام',
                    key: Key('balance_subtab_accounts'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              selected: <int>{_subTab},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) setState(() => _subTab = sel.first);
              },
            ),
          ),
        ),
        Expanded(
          child: switch (_subTab) {
            0 => _buildRecordTab(context, provider, currency),
            1 => _buildChartsTab(context, provider, currency),
            _ => _buildAccountsTab(context, provider, currency),
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SUB-TAB 0: Daily Record
  // ---------------------------------------------------------------------------
  Widget _buildRecordTab(
    BuildContext context,
    BalanceProvider provider,
    String currency,
  ) {
    final expensesProvider = context.watch<ExpensesProvider>();
    final incomesProvider = context.watch<IncomesProvider>();
    final familyProvider = context.watch<FamilyProvider>();
    final settingsProvider = context.watch<SettingsProvider>();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accounts = provider.activeAccounts;
    final globalRates = settingsProvider.assetRates;
    final live = _computeLiveTotals(accounts, globalRates);
    final prevSnap = provider.previousSnapshotBefore(provider.selectedDateKey);
    final deltaVsPrev =
        prevSnap != null ? (live.finalNet - prevSnap.finalNetTotal) : null;
    final hasSavedToday = provider.selectedDateSnapshot != null;
    final recentSnapshots = provider.snapshots.reversed.take(10).toList();

    _refreshReconciliationIfNeeded(
      provider,
      prevSnap,
      expensesProvider,
      incomesProvider,
    );

    final reconciliation = (prevSnap != null && _reconcileHasResult)
        ? BalanceAnalytics.computeReconciliation(
            previousSnapshot: prevSnap,
            currentFinalNet: live.finalNet,
            loggedExpenses: _reconcileLoggedExpenses,
            loggedIncomes: _reconcileLoggedIncomes,
          )
        : null;

    final familyRem = familyProvider
        .totalRemainingFamilyAllowances(expensesProvider.currentRange);
    final familyCount =
        familyProvider.memberSummaryCount(expensesProvider.currentRange);

    final obligationsForecast = BalanceAnalytics.computeUpcomingObligations(
      provider.allAccounts,
      provider.latestSnapshot,
      liveAmountsByAccountId: live.amounts,
      liveLimitsByAccountId: live.limits,
    );

    final showReminderBanner = settingsProvider.dailyBalanceReminderEnabled &&
        !provider.hasLoggedToday &&
        DateTime.now().hour >= settingsProvider.dailyBalanceReminderHour;

    return ListView(
      key: const ValueKey<String>('balance_record_view'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
      children: <Widget>[
        // Date stepper bar
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: <Widget>[
                IconButton(
                  tooltip: 'اليوم السابق',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => provider.stepSelectedDate(-1),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _pickDate(context, provider),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              DatePeriodCalculator.formatDayHeader(
                                provider.selectedDate,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'اليوم التالي',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => provider.stepSelectedDate(1),
                ),
              ],
            ),
          ),
        ),
        if (showReminderBanner) ...<Widget>[
          const SizedBox(height: 8),
          Card(
            key: const Key('daily_balance_reminder_banner'),
            color: const Color(0xFFEA580C).withValues(alpha: 0.12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.notifications_active_rounded,
                    color: Color(0xFFEA580C),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تذكير: لم تسجّل أرصدة اليوم بعد، احفظها الآن لمتابعة الصافي.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        // Live Hero Summary Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: isDark
                ? const LinearGradient(
                    colors: <Color>[Color(0xFF0F3D3E), Color(0xFF115E59)],
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                  )
                : const LinearGradient(
                    colors: <Color>[Color(0xFF0D9488), Color(0xFF0F766E)],
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                  ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  const Text(
                    'المجموع النهائي (الصافي)',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      color: Color(0xFFCCFBF1),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (deltaVsPrev != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '${deltaVsPrev >= 0 ? "+" : ""}${CurrencyFormatter.formatCompact(deltaVsPrev)} عن السابق',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: deltaVsPrev >= 0
                                ? const Color(0xFFBBF7D0)
                                : const Color(0xFFFECACA),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Directionality(
                textDirection: TextDirection.ltr,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    CurrencyFormatter.format(live.finalNet, symbol: currency),
                    key: const Key('balance_final_total_text'),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text(
                            'المجموع بدون فيزا المشتريات ومديونيتها',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              color: Color(0xFFCCFBF1),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            CurrencyFormatter.format(
                              live.totalWithoutCard,
                              symbol: currency,
                            ),
                            key: const Key('balance_without_card_text'),
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text(
                            'مديونية فيزا المشتريات المخصومة',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              color: Color(0xFFCCFBF1),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            CurrencyFormatter.format(
                              live.totalCardDebt,
                              symbol: currency,
                            ),
                            key: const Key('balance_card_debt_text'),
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              color: live.totalCardDebt > 0
                                  ? const Color(0xFFFDE68A)
                                  : Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (prevSnap != null) ...<Widget>[
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    key: const Key('copy_last_balance_button'),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () => _copyPreviousDay(context, provider),
                    icon: const Icon(Icons.content_copy_rounded, size: 16),
                    label: Text(
                      'نسخ آخر يوم (${DatePeriodCalculator.formatShortDate(prevSnap.date)})',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (reconciliation != null) ...<Widget>[
          const SizedBox(height: 10),
          _ReconciliationCard(
            result: reconciliation,
            currencySymbol: currency,
            previousDate: prevSnap!.date,
            onLogMissingExpense: () => _openQuickReconcileExpense(
              context,
              provider,
              prevSnap,
              reconciliation.missingExpenseAmount,
            ),
          ),
        ],
        if (obligationsForecast.obligations.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _UpcomingObligationsCard(
            forecast: obligationsForecast,
            currencySymbol: currency,
          ),
        ],
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const Key('open_asset_rates_button'),
            onPressed: () => _openAssetRatesSheet(context),
            icon: const Icon(Icons.currency_exchange_rounded, size: 18),
            label: const Text('أسعار الصرف والذهب'),
          ),
        ),
        const SizedBox(height: 10),
        if (accounts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'لا توجد أقسام رصيد نشطة. افتح تبويب "الأقسام" لإضافة حساب جديد.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          ...accounts.map((acc) {
            final id = acc.id ?? 0;
            final amountCtrl =
                _amountControllers.putIfAbsent(id, TextEditingController.new);
            final limitCtrl = acc.isCreditCard
                ? _limitControllers.putIfAbsent(id, TextEditingController.new)
                : null;
            final isNeg = _negativeFlags[id] == true;
            final isPrivacy = settingsProvider.privacyModeEnabled;
            final unitInfo = AssetUnits.byCode(acc.unitCode);
            final isConverted = acc.isForeignOrGold;
            final effectiveRate = isConverted
                ? AssetUnits.effectiveRate(
                    acc.unitCode,
                    globalRates,
                    fallbackRate: acc.unitRate,
                  )
                : 1.0;
            final availableVal = _parseAmount(amountCtrl.text);
            final limitVal = acc.isCreditCard
                ? (limitCtrl!.text.trim().isNotEmpty
                    ? math.max(0.0, _parseAmount(limitCtrl.text))
                    : acc.creditLimit)
                : 0.0;
            final debtVal = (acc.isCreditCard && limitVal > 0)
                ? math.max(0.0, limitVal - availableVal)
                : 0.0;
            final utilRatio = (acc.isCreditCard && limitVal > 0)
                ? (debtVal / limitVal).clamp(0.0, 1.0)
                : 0.0;

            if (acc.autoSyncFamilyAllowance) {
              _maybeAutoPrefillFamilyAllowance(
                provider,
                acc,
                familyRem,
                hasSavedToday,
              );
            }

            final signedVal = live.amounts[id] ?? 0.0;
            final goal = (!acc.isCreditCard && acc.targetAmount > 0)
                ? BalanceAnalytics.computeGoalProgress(
                    currentAmount: signedVal,
                    targetAmount: acc.targetAmount,
                    targetDate: acc.targetDate,
                  )
                : null;
            final roi = (!acc.isCreditCard && acc.investedCapital > 0)
                ? BalanceAnalytics.computeInvestmentReturn(
                    currentValue: signedVal,
                    investedCapital: acc.investedCapital,
                  )
                : null;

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
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: acc.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(acc.icon, color: acc.color, size: 19),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  acc.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (acc.kind != BalanceAccountKind.asset ||
                                    isConverted)
                                  Text(
                                    [
                                      if (acc.kind != BalanceAccountKind.asset)
                                        acc.kind.labelAr,
                                      if (isConverted) unitInfo.labelAr,
                                    ].join(' · '),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: acc.color,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (acc.autoSyncFamilyAllowance) ...<Widget>[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                familyCount > 0
                                    ? 'مربوط بالأسرة · المتبقي: ${CurrencyFormatter.format(familyRem, symbol: currency)}'
                                    : 'مربوط بالأسرة (أضف أعضاء من تبويب الأسرة)',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: const Color(0xFF0369A1),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            ActionChip(
                              key: Key('sync_family_allowance_button_$id'),
                              avatar: const Icon(
                                Icons.sync_rounded,
                                size: 16,
                                color: Color(0xFF0284C7),
                              ),
                              label: const Text('سحب من الأسرة'),
                              onPressed: () {
                                setState(() {
                                  amountCtrl.text = _formatPlain(familyRem);
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      if (acc.isCreditCard) ...<Widget>[
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: TextField(
                            key: Key('card_limit_field_$id'),
                            controller: limitCtrl,
                            obscureText: isPrivacy,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'حد فيزا المشتريات الإجمالي ($currency)',
                              hintText: '0',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: TextField(
                            key: Key('card_available_field_$id'),
                            controller: amountCtrl,
                            obscureText: isPrivacy,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'الرصيد المتاح للشراء ($currency)',
                              hintText: '0',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          key: Key('card_debt_box_$id'),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: debtVal > 0
                                ? const Color(0xFFDC2626).withValues(alpha: 0.10)
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      'مديونية الفيزا المحسوبة',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      CurrencyFormatter.format(
                                        debtVal,
                                        symbol: currency,
                                      ),
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        color: debtVal > 0
                                            ? colors.error
                                            : const Color(0xFF16A34A),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (limitVal > 0) ...<Widget>[
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(5),
                                  child: LinearProgressIndicator(
                                    value: utilRatio,
                                    minHeight: 6,
                                    color: utilRatio > 0.75
                                        ? colors.error
                                        : const Color(0xFFD97706),
                                    backgroundColor: colors.outlineVariant
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'نسبة الاستخدام: ${(utilRatio * 100).toStringAsFixed(0)}% من أصل ${CurrencyFormatter.format(limitVal, symbol: currency)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (acc.statementDay != null ||
                                  acc.dueDay != null) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  '${acc.statementDay != null ? "كشف الحساب: يوم ${acc.statementDay}" : ""}'
                                  '${acc.statementDay != null && acc.dueDay != null ? " · " : ""}'
                                  '${acc.dueDay != null ? "السداد: يوم ${acc.dueDay}" : ""}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ] else if (acc.allowsNegative) ...<Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            FilledButton.tonal(
                              key: Key('toggle_sign_account_$id'),
                              style: FilledButton.styleFrom(
                                backgroundColor: isNeg
                                    ? const Color(0xFFDC2626)
                                        .withValues(alpha: 0.16)
                                    : const Color(0xFF16A34A)
                                        .withValues(alpha: 0.16),
                                foregroundColor: isNeg
                                    ? colors.error
                                    : const Color(0xFF15803D),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () {
                                setState(() {
                                  _negativeFlags[id] = !isNeg;
                                });
                              },
                              child: Text(
                                isNeg ? '− سالب' : '+ موجب',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: TextField(
                                  key: Key('balance_amount_field_$id'),
                                  controller: amountCtrl,
                                  obscureText: isPrivacy,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  onChanged: (val) {
                                    if (val.trim().startsWith('-')) {
                                      setState(() => _negativeFlags[id] = true);
                                    } else {
                                      setState(() {});
                                    }
                                  },
                                  decoration: InputDecoration(
                                    labelText: isConverted
                                        ? 'الكمية (${unitInfo.labelAr})'
                                        : 'القيمة ($currency)',
                                    hintText: '0',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else ...<Widget>[
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: TextField(
                            key: Key('balance_amount_field_$id'),
                            controller: amountCtrl,
                            obscureText: isPrivacy,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: isConverted
                                  ? 'الكمية (${unitInfo.labelAr})'
                                  : 'الرصيد ($currency)',
                              hintText: '0',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                      if (isConverted) ...<Widget>[
                        const SizedBox(height: 8),
                        Container(
                          key: Key('converted_value_$id'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '≈ ${CurrencyFormatter.format(signedVal, symbol: currency)} · السعر: ${CurrencyFormatter.formatNumber(effectiveRate)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      if (goal != null) ...<Widget>[
                        const SizedBox(height: 10),
                        Container(
                          key: Key('goal_progress_$id'),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      'الهدف الادخاري: ${CurrencyFormatter.format(goal.targetAmount, symbol: currency)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${goal.progressPercent.toStringAsFixed(0)}%',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: LinearProgressIndicator(
                                  value: (goal.progressPercent / 100.0)
                                      .clamp(0.0, 1.0),
                                  minHeight: 6,
                                  color: colors.primary,
                                  backgroundColor: colors.outlineVariant
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                goal.remainingAmount <= 0
                                    ? 'تم تحقيق الهدف بالكامل!'
                                    : 'المتبقي: ${CurrencyFormatter.format(goal.remainingAmount, symbol: currency)}'
                                        '${goal.requiredMonthlySaving != null && goal.requiredMonthlySaving! > 0 ? " · المطلوب شهرياً: ${CurrencyFormatter.format(goal.requiredMonthlySaving!, symbol: currency)}" : ""}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (roi != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Container(
                          key: Key('investment_roi_$id'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: (roi.isProfit
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFDC2626))
                                .withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Text(
                                'رأس المال: ${CurrencyFormatter.format(roi.investedCapital, symbol: currency)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '${roi.isProfit ? "+" : ""}${CurrencyFormatter.format(roi.profitOrLoss, symbol: currency)} (${roi.isProfit ? "+" : ""}${roi.returnPercent.toStringAsFixed(1)}%)',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: roi.isProfit
                                        ? const Color(0xFF15803D)
                                        : colors.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 6),
        TextField(
          controller: _noteController,
          decoration: const InputDecoration(
            labelText: 'ملاحظة اليوم (اختياري)',
            hintText: 'مثال: بعد قبض الراتب أو دفع قسط الشقة',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('save_daily_balance_button'),
          onPressed: accounts.isEmpty ? null : () => _saveToday(context, provider),
          icon: const Icon(Icons.save_rounded),
          label: Text(
            hasSavedToday ? 'تحديث رصيد هذا اليوم' : 'حفظ الرصيد اليومي',
          ),
        ),
        if (recentSnapshots.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'أحدث الأيام المسجلة (${provider.snapshots.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('export_record_report_button'),
                onPressed: () =>
                    _showExportReportSheet(context, provider, currency),
                icon: const Icon(Icons.ios_share_rounded, size: 17),
                label: const Text('تصدير'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...recentSnapshots.map((snap) {
            final isSelected = snap.dateKey == provider.selectedDateKey;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                color: isSelected
                    ? colors.primary.withValues(alpha: 0.08)
                    : null,
                child: ListTile(
                  onTap: () => provider.setSelectedDate(snap.date),
                  leading: CircleAvatar(
                    backgroundColor: colors.primary.withValues(alpha: 0.14),
                    child: Icon(
                      Icons.event_available_rounded,
                      color: colors.primary,
                      size: 19,
                    ),
                  ),
                  title: Text(
                    DatePeriodCalculator.formatShortDate(snap.date),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'بدون فيزا: ${CurrencyFormatter.format(snap.totalWithoutCreditCard, symbol: currency)}'
                    '${snap.totalCreditCardDebt > 0 ? " · مديونية: ${CurrencyFormatter.format(snap.totalCreditCardDebt, symbol: currency)}" : ""}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          CurrencyFormatter.format(
                            snap.finalNetTotal,
                            symbol: currency,
                          ),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'حذف اليوم',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: colors.error,
                          size: 19,
                        ),
                        onPressed: () => provider.deleteSnapshot(snap.dateKey),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SUB-TAB 1: Charts & Analysis
  // ---------------------------------------------------------------------------
  Widget _buildChartsTab(
    BuildContext context,
    BalanceProvider provider,
    String currency,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final series = provider.dailySeries;
    final insights = provider.periodInsights;
    final weekPoints = provider.sameWeekComparison;
    final allocation = provider.latestAllocation;
    final allAccounts = provider.allAccounts;
    final months = provider.availableMonths;

    final primaryMetricLabel = switch (provider.metric) {
      BalanceChartMetric.finalNet => 'الصافي النهائي',
      BalanceChartMetric.withoutCreditCard => 'بدون فيزا المشتريات',
      BalanceChartMetric.creditCardDebt => 'مديونية الفيزا',
      BalanceChartMetric.singleAccount => allAccounts
              .where((a) => a.id == provider.selectedAccountId)
              .map((a) => a.name)
              .firstOrNull ??
          'قسم محدد',
    };

    return ListView(
      key: const ValueKey<String>('balance_charts_view'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
      children: <Widget>[
        // Chart Mode selector
        SegmentedButton<BalanceChartMode>(
          showSelectedIcon: false,
          segments: BalanceChartMode.values
              .map(
                (m) => ButtonSegment<BalanceChartMode>(
                  value: m,
                  label: Text(
                    m.labelAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          selected: <BalanceChartMode>{provider.chartMode},
          onSelectionChanged: (sel) {
            if (sel.isNotEmpty) provider.setChartMode(sel.first);
          },
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: OutlinedButton.icon(
            key: const Key('export_balance_report_button'),
            onPressed: () =>
                _showExportReportSheet(context, provider, currency),
            icon: const Icon(Icons.ios_share_rounded, size: 17),
            label: const Text('تصدير تقرير شهري (CSV / PDF)'),
          ),
        ),
        const SizedBox(height: 8),

        // Metric chips (not needed on Distribution view)
        if (provider.chartMode != BalanceChartMode.assetDistribution) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'المؤشر المعروض',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        ChoiceChip(
                          label: const Text('الصافي النهائي'),
                          selected:
                              provider.metric == BalanceChartMetric.finalNet,
                          onSelected: (_) =>
                              provider.setMetric(BalanceChartMetric.finalNet),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('بدون الفيزا'),
                          selected: provider.metric ==
                              BalanceChartMetric.withoutCreditCard,
                          onSelected: (_) => provider
                              .setMetric(BalanceChartMetric.withoutCreditCard),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('مديونية الفيزا'),
                          selected: provider.metric ==
                              BalanceChartMetric.creditCardDebt,
                          onSelected: (_) => provider
                              .setMetric(BalanceChartMetric.creditCardDebt),
                        ),
                        ...allAccounts.where((a) => !a.isArchived).map((acc) {
                          final selected = provider.metric ==
                                  BalanceChartMetric.singleAccount &&
                              provider.selectedAccountId == acc.id;
                          return Padding(
                            padding: const EdgeInsetsDirectional.only(start: 6),
                            child: ChoiceChip(
                              avatar:
                                  Icon(acc.icon, size: 15, color: acc.color),
                              label: Text(
                                acc.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              selected: selected,
                              onSelected: (_) => provider.setMetric(
                                BalanceChartMetric.singleAccount,
                                accountId: acc.id,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (provider.chartMode == BalanceChartMode.dailyCurve) ...<Widget>[
          // Range & Month filters
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (var i = 0;
                            i < BalanceRangePreset.values.length;
                            i++) ...<Widget>[
                          if (i > 0) const SizedBox(width: 6),
                          ChoiceChip(
                            label: Text(BalanceRangePreset.values[i].labelAr),
                            selected: provider.rangePreset ==
                                BalanceRangePreset.values[i],
                            onSelected: (_) => provider
                                .setRangePreset(BalanceRangePreset.values[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (provider.rangePreset ==
                      BalanceRangePreset.singleMonth) ...<Widget>[
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        IconButton(
                          tooltip: 'الشهر السابق',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () => provider.stepActiveMonth(-1),
                        ),
                        Expanded(
                          child: Text(
                            provider.activeMonth.labelAr,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'الشهر التالي',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => provider.stepActiveMonth(1),
                        ),
                      ],
                    ),
                  ] else if (provider.rangePreset ==
                      BalanceRangePreset.customMonths) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      'اختر أكثر من شهر للمقارنة:',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: months.map((mk) {
                        final selected = provider.customMonths.contains(mk);
                        return FilterChip(
                          label: Text(mk.labelAr),
                          selected: selected,
                          onSelected: (_) => provider.toggleCustomMonth(mk),
                        );
                      }).toList(),
                    ),
                  ],
                  if (provider.metric == BalanceChartMetric.finalNet) ...<Widget>[
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilterChip(
                        avatar: const Icon(Icons.stacked_line_chart_rounded,
                            size: 16),
                        label: const Text('خط مزدوج (مع بدون الفيزا)'),
                        selected: provider.showDualLineOverlay,
                        onSelected: provider.setShowDualLineOverlay,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'مخطط الرصيد على الأيام',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  BalanceLineChart(
                    points: series,
                    currencySymbol: currency,
                    primaryLabel: primaryMetricLabel,
                    secondaryLabel: provider.showDualLineOverlay &&
                            provider.metric == BalanceChartMetric.finalNet
                        ? 'بدون الفيزا'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _InsightsGrid(insights: insights, currencySymbol: currency),
        ] else if (provider.chartMode ==
            BalanceChartMode.sameWeekAcrossMonths) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'تقييم نفس الأسبوع في أشهر مختلفة',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <int>[1, 2, 3, 4].map((w) {
                      return ChoiceChip(
                        key: Key('compare_week_$w'),
                        label: Text(BalanceAnalytics.weekLabelAr(w)),
                        selected: provider.selectedWeekOfMonth == w,
                        onSelected: (_) => provider.setSelectedWeekOfMonth(w),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <int>[3, 6, 12].map((count) {
                      return ChoiceChip(
                        label: Text(count == 12 ? 'آخر سنة' : 'آخر $count شهور'),
                        selected: provider.rangePreset !=
                                BalanceRangePreset.customMonths &&
                            provider.weekCompareCount == count,
                        onSelected: (_) => provider.setWeekCompareCount(count),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: WeekAggregation.values.map((agg) {
                      return ChoiceChip(
                        label: Text(agg.labelAr),
                        selected: provider.weekAggregation == agg,
                        onSelected: (_) => provider.setWeekAggregation(agg),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: BalanceWeekCompareChart(
                points: weekPoints,
                currencySymbol: currency,
                aggregationLabel: provider.weekAggregation.labelAr,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ...weekPoints.where((p) => p.hasData).toList().reversed.map((p) {
            final pct = p.deltaPercent;
            final isUp = (p.deltaFromPrevMonth ?? 0) >= 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  title: Text(
                    p.month.labelAr,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'أدنى: ${CurrencyFormatter.formatCompact(p.minVal)} · أعلى: ${CurrencyFormatter.formatCompact(p.maxVal)} · ${p.recordedDays} أيام',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          CurrencyFormatter.format(p.value, symbol: currency),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (p.deltaFromPrevMonth != null)
                        Text(
                          '${isUp ? "+" : ""}${CurrencyFormatter.formatCompact(p.deltaFromPrevMonth!)}${pct != null ? " (${isUp ? "+" : ""}${pct.toStringAsFixed(1)}%)" : ""}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isUp
                                ? const Color(0xFF16A34A)
                                : const Color(0xFFDC2626),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ] else ...<Widget>[
          _buildDistributionView(context, allocation, provider.latestSnapshot, currency),
        ],
      ],
    );
  }

  Widget _buildDistributionView(
    BuildContext context,
    List<AccountAllocationItem> items,
    DailyBalanceSnapshot? latest,
    String currency,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (latest == null || items.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'سجّل أول يوم رصيد لعرض توزيع الأصول والمديونية.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final positiveItems = items
        .where((i) => i.kind != BalanceAccountKind.creditCard && i.amount > 0)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: <Widget>[
                Text(
                  'توزيع الأرصدة (${DatePeriodCalculator.formatShortDate(latest.date)})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                if (positiveItems.isNotEmpty)
                  SizedBox(
                    width: 170,
                    height: 170,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        CustomPaint(
                          size: const Size.square(170),
                          painter: _BalanceDonutPainter(
                            items: positiveItems,
                            trackColor: colors.surfaceContainerHighest,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                'الصافي',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    CurrencyFormatter.format(
                                      latest.finalNetTotal,
                                      symbol: currency,
                                    ),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                ...items.map((item) {
                  final color = Color(item.colorValue);
                  final isCard = item.kind == BalanceAccountKind.creditCard;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              CategoryPresets.iconForKey(item.iconKey),
                              size: 18,
                              color: color,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                isCard
                                    ? 'مديونية: ${CurrencyFormatter.format(item.debt, symbol: currency)}'
                                    : CurrencyFormatter.format(
                                        item.amount,
                                        symbol: currency,
                                      ),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: (isCard && item.debt > 0) ||
                                          item.amount < 0
                                      ? colors.error
                                      : colors.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: isCard
                                ? (item.creditLimit > 0
                                    ? (item.debt / item.creditLimit)
                                        .clamp(0.0, 1.0)
                                    : 0.0)
                                : (item.sharePercent / 100.0).clamp(0.0, 1.0),
                            minHeight: 6,
                            color: isCard ? colors.error : color,
                            backgroundColor: colors.surfaceContainerHighest,
                          ),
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
    );
  }

  // ---------------------------------------------------------------------------
  // SUB-TAB 2: Manage & Reorder Accounts
  // ---------------------------------------------------------------------------
  Widget _buildAccountsTab(
    BuildContext context,
    BalanceProvider provider,
    String currency,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = provider.activeAccounts;
    final archived = provider.archivedAccounts;

    return CustomScrollView(
      key: const ValueKey<String>('balance_accounts_view'),
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                FilledButton.icon(
                  key: const Key('add_balance_account_button'),
                  onPressed: () => _addAccount(context, provider),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('إضافة قسم رصيد جديد'),
                ),
                const SizedBox(height: 12),
                Text(
                  'أقسام الرصيد النشطة (${active.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'اسحب القسم أو استخدم الأسهم لتغيير الترتيب الظاهر في شاشة التسجيل',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverReorderableList(
            itemCount: active.length,
            onReorderItem: (oldIndex, newIndex) =>
                provider.reorderAccounts(oldIndex, newIndex),
            itemBuilder: (context, index) {
              final acc = active[index];
              final id = acc.id;
              final isFirst = index == 0;
              final isLast = index == active.length - 1;

              return Padding(
                key: ValueKey<String>('reorder_bal_acc_${id ?? acc.name}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: <Widget>[
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: acc.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(acc.icon, color: acc.color, size: 19),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _editAccount(context, provider, acc),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  acc.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  () {
                                    final parts = <String>[acc.kind.labelAr];
                                    if (acc.isForeignOrGold) {
                                      parts.add(
                                        AssetUnits.byCode(acc.unitCode)
                                            .shortUnit,
                                      );
                                    }
                                    if (acc.isCreditCard && acc.creditLimit > 0) {
                                      parts.add(
                                        'الحد: ${CurrencyFormatter.formatCompact(acc.creditLimit)}',
                                      );
                                    }
                                    if (acc.autoSyncFamilyAllowance) {
                                      parts.add('ربط الأسرة');
                                    }
                                    if (acc.dueDay != null) {
                                      parts.add('سداد يوم ${acc.dueDay}');
                                    }
                                    if (acc.targetAmount > 0) {
                                      parts.add('هدف');
                                    }
                                    if (acc.investedCapital > 0) {
                                      parts.add('ROI');
                                    }
                                    return parts.join(' · ');
                                  }(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          key: Key('balance_acc_up_${acc.name}'),
                          tooltip: 'تحريك لأعلى',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: const Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 20,
                          ),
                          onPressed: (isFirst || id == null)
                              ? null
                              : () => provider.moveAccount(id, moveUp: true),
                        ),
                        IconButton(
                          key: Key('balance_acc_down_${acc.name}'),
                          tooltip: 'تحريك لأسفل',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                          ),
                          onPressed: (isLast || id == null)
                              ? null
                              : () => provider.moveAccount(id, moveUp: false),
                        ),
                        IconButton(
                          tooltip: 'تعديل',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _editAccount(context, provider, acc),
                        ),
                        IconButton(
                          tooltip: 'حذف أو أرشفة',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: colors.error,
                          ),
                          onPressed: () =>
                              _handleDeleteAccount(context, provider, acc),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (archived.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            sliver: SliverToBoxAdapter(
              child: Card(
                child: ExpansionTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  collapsedShape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  leading: Icon(
                    Icons.archive_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                  title: Text(
                    'الأقسام المؤرشفة (${archived.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  children: archived.map((acc) {
                    final id = acc.id;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: acc.color.withValues(alpha: 0.14),
                        child: Icon(acc.icon, color: acc.color, size: 19),
                      ),
                      title: Text(acc.name),
                      trailing: TextButton.icon(
                        onPressed: id == null
                            ? null
                            : () => provider.archiveAccount(id, archived: false),
                        icon: const Icon(Icons.unarchive_outlined, size: 18),
                        label: const Text('استعادة'),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          )
        else
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ],
    );
  }
}

class _InsightsGrid extends StatelessWidget {
  const _InsightsGrid({
    required this.insights,
    required this.currencySymbol,
  });

  final BalancePeriodInsights insights;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final isUp = insights.periodChange >= 0;
    final changeStr = insights.periodChangePercent != null
        ? '${isUp ? "+" : ""}${CurrencyFormatter.formatCompact(insights.periodChange)} (${isUp ? "+" : ""}${insights.periodChangePercent!.toStringAsFixed(1)}%)'
        : CurrencyFormatter.format(insights.periodChange, symbol: currencySymbol);

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiTile(
                label: 'التغير في الفترة',
                value: changeStr,
                color: isUp ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: insights.maxDate != null
                    ? 'أعلى (${DatePeriodCalculator.formatShortDate(insights.maxDate!)})'
                    : 'أعلى رصيد',
                value: CurrencyFormatter.format(
                  insights.maxValue,
                  symbol: currencySymbol,
                ),
                color: const Color(0xFF2563EB),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiTile(
                label: insights.minDate != null
                    ? 'أدنى (${DatePeriodCalculator.formatShortDate(insights.minDate!)})'
                    : 'أدنى رصيد',
                value: CurrencyFormatter.format(
                  insights.minValue,
                  symbol: currencySymbol,
                ),
                color: const Color(0xFFD97706),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: 'المتوسط · سلسلة التسجيل',
                value:
                    '${CurrencyFormatter.formatCompact(insights.averageValue)} · ${insights.currentStreakDays} يوم',
                color: const Color(0xFF7C3AED),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceDonutPainter extends CustomPainter {
  _BalanceDonutPainter({
    required this.items,
    required this.trackColor,
  });

  final List<AccountAllocationItem> items;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.14;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.width - strokeWidth) / 2,
    );
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    final total = items.fold<double>(0.0, (sum, i) => sum + i.amount);
    if (total <= 0) return;

    final gap = items.length > 1 ? 0.04 : 0.0;
    var startAngle = -math.pi / 2;
    for (final item in items) {
      final rawSweep = (item.amount / total) * 2 * math.pi;
      final sweep = math.max(0.02, rawSweep - gap);
      canvas.drawArc(
        rect,
        startAngle + gap / 2,
        sweep,
        false,
        Paint()
          ..color = Color(item.colorValue)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _BalanceDonutPainter oldDelegate) =>
      oldDelegate.items != items || oldDelegate.trackColor != trackColor;
}

class _ReconciliationCard extends StatelessWidget {
  const _ReconciliationCard({
    required this.result,
    required this.currencySymbol,
    required this.previousDate,
    required this.onLogMissingExpense,
  });

  final ReconciliationResult result;
  final String currencySymbol;
  final DateTime previousDate;
  final VoidCallback onLogMissingExpense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final (IconData icon, Color accent, String title) = switch (result.status) {
      ReconciliationStatus.matched => (
          Icons.verified_rounded,
          const Color(0xFF16A34A),
          'مطابق 100% مع المصروفات والدخل',
        ),
      ReconciliationStatus.unloggedExpenses => (
          Icons.warning_amber_rounded,
          const Color(0xFFD97706),
          'مصاريف غير مسجلة: ${CurrencyFormatter.format(result.missingExpenseAmount, symbol: currencySymbol)}',
        ),
      ReconciliationStatus.unloggedIncome => (
          Icons.trending_up_rounded,
          const Color(0xFF2563EB),
          'زيادة غير مسجلة: +${CurrencyFormatter.format(result.extraIncomeAmount, symbol: currencySymbol)}',
        ),
    };

    return Card(
      key: const Key('reconciliation_card'),
      color: accent.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: accent, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'منذ ${DatePeriodCalculator.formatShortDate(previousDate)} · تغيّر الرصيد: ${CurrencyFormatter.formatCompact(result.actualBalanceChange)} · المتوقع (الدخل − المصروف): ${CurrencyFormatter.formatCompact(result.expectedChange)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (result.status == ReconciliationStatus.unloggedExpenses) ...<Widget>[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.tonalIcon(
                  key: const Key('reconcile_log_expense_button'),
                  onPressed: onLogMissingExpense,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: const Text('تسجيل الفرق كمصروف'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UpcomingObligationsCard extends StatelessWidget {
  const _UpcomingObligationsCard({
    required this.forecast,
    required this.currencySymbol,
  });

  final ObligationsForecast forecast;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasUrgent = forecast.obligations.any((o) => o.isUrgent);

    return Card(
      key: const Key('upcoming_obligations_card'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  hasUrgent
                      ? Icons.notification_important_rounded
                      : Icons.event_note_rounded,
                  color: hasUrgent ? colors.error : colors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'مواعيد السداد والأقساط القادمة',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...forecast.obligations.map((o) {
              final badgeColor = o.isUrgent
                  ? colors.error
                  : (o.daysUntilDue <= 10
                      ? const Color(0xFFD97706)
                      : colors.primary);
              final daysLabel = o.daysUntilDue == 0
                  ? 'اليوم'
                  : 'متبقي ${o.daysUntilDue} يوم';

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            o.accountName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            o.nextStatementDate != null
                                ? 'الكشف: ${DatePeriodCalculator.formatShortDate(o.nextStatementDate!)} · السداد: ${DatePeriodCalculator.formatShortDate(o.nextDueDate)}'
                                : 'السداد: ${DatePeriodCalculator.formatShortDate(o.nextDueDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            CurrencyFormatter.format(
                              o.amountDue,
                              symbol: currencySymbol,
                            ),
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: o.isUrgent ? colors.error : colors.onSurface,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            daysLabel,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            const Divider(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  'السيولة المتوقعة بعد السداد (30 يوم)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    CurrencyFormatter.format(
                      forecast.projectedLiquidityAfterDues,
                      symbol: currencySymbol,
                    ),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: forecast.projectedLiquidityAfterDues < 0
                          ? colors.error
                          : colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AssetRatesSheet extends StatefulWidget {
  const _AssetRatesSheet({required this.initialRates});

  final Map<String, double> initialRates;

  @override
  State<_AssetRatesSheet> createState() => _AssetRatesSheetState();
}

class _AssetRatesSheetState extends State<_AssetRatesSheet> {
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    for (final unit in AssetUnits.convertible) {
      final rate = AssetUnits.effectiveRate(unit.code, widget.initialRates);
      _controllers[unit.code] = TextEditingController(
        text: rate.toStringAsFixed(rate == rate.truncateToDouble() ? 0 : 2),
      );
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final next = <String, double>{};
    for (final unit in AssetUnits.convertible) {
      final raw = ArabicNormalizer.normalizeDigits(
        _controllers[unit.code]?.text.trim() ?? '',
      ).replaceAll(',', '').replaceAll('٫', '.');
      final parsed = double.tryParse(raw);
      if (parsed != null && parsed > 0) {
        next[unit.code] = parsed;
      }
    }
    await context.read<SettingsProvider>().setAssetRates(next);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              'أسعار الصرف والذهب (مقابل $currency)',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'تُستخدم هذه الأسعار لتحويل أرصدة العملات الأجنبية وعيارات الذهب تلقائياً إلى عملة التطبيق.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ...AssetUnits.convertible.map((unit) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    key: Key('asset_rate_field_${unit.code}'),
                    controller: _controllers[unit.code],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: '${unit.labelAr} ($currency)',
                      hintText: unit.defaultRate.toString(),
                      isDense: true,
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('save_asset_rates_button'),
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('حفظ الأسعار'),
            ),
          ],
        ),
      ),
    );
  }
}


