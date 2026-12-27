import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/widget/home_widget_bridge.dart';
import 'package:masarify/presentation/screens/add_edit_expense_screen.dart';
import 'package:masarify/presentation/screens/categories_screen.dart';
import 'package:masarify/presentation/screens/daily_balance_screen.dart';
import 'package:masarify/presentation/screens/family_screen.dart';
import 'package:masarify/presentation/screens/home_screen.dart';
import 'package:masarify/presentation/screens/recurring_expenses_screen.dart';
import 'package:masarify/presentation/screens/reports_screen.dart';
import 'package:masarify/presentation/screens/settings_screen.dart';
import 'package:masarify/presentation/widgets/update_dialog.dart';
import 'package:masarify/state/balance_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:masarify/state/update_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Root navigation shell with 5 Arabic tabs (Expenses, Daily Balance, Reports,
/// Family, Settings), Privacy Mode toggle, Categories shortcut, Dark Mode toggle,
/// Home Widget syncing/quick-actions, and Add Expense FAB.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0;
  bool _startupCheckScheduled = false;
  bool _quickActionListenerAttached = false;
  bool _handlingQuickAction = false;
  HomeWidgetBridge? _widgetBridge;
  String? _lastWidgetSignature;

  static const List<String> _titles = <String>[
    'مصاريفي',
    'الرصيد اليومي',
    'التقارير',
    'الأسرة',
    'الإعدادات',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_startupCheckScheduled) {
      final settings = Provider.of<SettingsProvider>(context);
      if (settings.isLoaded) {
        _scheduleStartupUpdateCheck(settings);
      }
    }
    if (!_quickActionListenerAttached) {
      _quickActionListenerAttached = true;
      _widgetBridge = context.read<HomeWidgetBridge>();
      _widgetBridge?.setQuickActionListener(_handleQuickAction);
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final pending = await _widgetBridge?.consumePendingAction();
        if (pending != null && pending.isNotEmpty && mounted) {
          await _handleQuickAction(pending);
        }
      });
    }
  }

  @override
  void dispose() {
    _widgetBridge?.setQuickActionListener(null);
    super.dispose();
  }

  Future<void> _handleQuickAction(String action) async {
    if (!mounted || _handlingQuickAction) return;
    _handlingQuickAction = true;
    try {
      switch (action) {
        case 'add_expense':
          setState(() => _currentIndex = 0);
          await _openAddExpense(startWithCalculator: false);
          break;
        case 'add_expense_calc':
          setState(() => _currentIndex = 0);
          await _openAddExpense(startWithCalculator: true);
          break;
        case 'daily_balance':
          setState(() => _currentIndex = 1);
          break;
      }
    } finally {
      _handlingQuickAction = false;
    }
  }

  void _scheduleStartupUpdateCheck(SettingsProvider settings) {
    _startupCheckScheduled = true;
    final updateProvider = context.read<UpdateProvider>();
    final effectiveUrl = settings.updateManifestUrl.trim().isEmpty
        ? kDefaultUpdateManifestUrl
        : settings.updateManifestUrl.trim();
    if (!settings.autoCheckUpdates || updateProvider.hasRunAutoCheck) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final result = await updateProvider.checkForUpdates(
        effectiveUrl,
        silent: true,
      );
      if (!mounted || !result.hasUpdate) return;
      await UpdateDialog.show(context);
    });
  }

  Future<void> _openAddExpense({bool startWithCalculator = false}) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEditExpenseScreen(
          startWithCalculator: startWithCalculator,
        ),
      ),
    );
  }

  Future<void> _openCategoriesScreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('أقسام المصروفات')),
          body: const CategoriesScreen(),
        ),
      ),
    );
  }

  Future<void> _openRecurringScreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const RecurringExpensesScreen(),
      ),
    );
  }

  void _jumpToCategoryExpenses(int categoryId) {
    context.read<ExpensesProvider>().filterByCategory(categoryId);
    setState(() => _currentIndex = 0);
  }

  void _syncWidgetSummaryIfNeeded({
    required double todayTotal,
    required double monthTotal,
    required double netBalance,
    required String currency,
    required bool privacyMode,
  }) {
    final todayStr = CurrencyFormatter.format(
      todayTotal,
      symbol: currency,
      respectPrivacy: false,
    );
    final monthStr = CurrencyFormatter.format(
      monthTotal,
      symbol: currency,
      respectPrivacy: false,
    );
    final netStr = CurrencyFormatter.format(
      netBalance,
      symbol: currency,
      respectPrivacy: false,
    );
    final sig = '$todayStr|$monthStr|$netStr|$currency|$privacyMode';
    if (sig == _lastWidgetSignature) return;
    _lastWidgetSignature = sig;
    final bridge = _widgetBridge;
    if (bridge == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      bridge.updateWidgetSummary(
        todayTotal: todayStr,
        monthTotal: monthStr,
        netBalance: netStr,
        currency: currency,
        privacyMode: privacyMode,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final settings = context.watch<SettingsProvider>();
    final expenses = context.watch<ExpensesProvider>();
    final balance = context.watch<BalanceProvider>();

    _syncWidgetSummaryIfNeeded(
      todayTotal: expenses.todayTotal,
      monthTotal: expenses.totalAmount,
      netBalance: balance.latestSnapshot?.finalNetTotal ?? 0.0,
      currency: settings.currencySymbol,
      privacyMode: settings.privacyModeEnabled,
    );

    final pages = <Widget>[
      HomeScreen(onOpenRecurring: _openRecurringScreen),
      const DailyBalanceScreen(),
      ReportsScreen(onCategorySelected: _jumpToCategoryExpenses),
      const FamilyScreen(),
      SettingsScreen(
        onOpenCategories: _openCategoriesScreen,
        onOpenRecurring: _openRecurringScreen,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_currentIndex]),
        actions: <Widget>[
          IconButton(
            key: const Key('appbar_privacy_toggle'),
            tooltip: settings.privacyModeEnabled
                ? 'إظهار الأرقام'
                : 'وضع الخصوصية (إخفاء الأرقام)',
            icon: Icon(
              settings.privacyModeEnabled
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
            ),
            onPressed: () {
              context.read<SettingsProvider>().togglePrivacyMode();
            },
          ),
          IconButton(
            key: const Key('appbar_categories_button'),
            tooltip: 'أقسام المصروفات',
            icon: const Icon(Icons.grid_view_rounded),
            onPressed: _openCategoriesScreen,
          ),
          IconButton(
            key: const Key('appbar_theme_toggle'),
            tooltip: isDark ? 'التبديل للوضع الفاتح' : 'التبديل للوضع الداكن',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
            onPressed: () {
              context.read<SettingsProvider>().toggleDarkMode(brightness);
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      floatingActionButton: (_currentIndex == 0 || _currentIndex == 2)
          ? FloatingActionButton.extended(
              key: const Key('fab_add_expense'),
              onPressed: () => _openAddExpense(),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'إضافة مصروف',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) =>
            setState(() => _currentIndex = index),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'المصروفات',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'الرصيد',
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline_rounded),
            selectedIcon: Icon(Icons.pie_chart_rounded),
            label: 'التقارير',
          ),
          NavigationDestination(
            icon: Icon(Icons.family_restroom_outlined),
            selectedIcon: Icon(Icons.family_restroom_rounded),
            label: 'الأسرة',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}
