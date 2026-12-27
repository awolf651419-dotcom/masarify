import 'package:masarify/presentation/screens/add_edit_expense_screen.dart';
import 'package:masarify/presentation/screens/categories_screen.dart';
import 'package:masarify/presentation/screens/daily_balance_screen.dart';
import 'package:masarify/presentation/screens/family_screen.dart';
import 'package:masarify/presentation/screens/home_screen.dart';
import 'package:masarify/presentation/screens/reports_screen.dart';
import 'package:masarify/presentation/screens/settings_screen.dart';
import 'package:masarify/presentation/widgets/update_dialog.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:masarify/state/update_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Root navigation shell with 5 Arabic tabs (Expenses, Daily Balance, Reports,
/// Family, Settings), AppBar shortcut to Expense Categories, Dark Mode toggle,
/// and Add Expense FAB.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0;
  bool _startupCheckScheduled = false;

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
  }

  void _scheduleStartupUpdateCheck(SettingsProvider settings) {
    _startupCheckScheduled = true;
    final updateProvider = context.read<UpdateProvider>();
    if (!settings.autoCheckUpdates ||
        settings.updateManifestUrl.trim().isEmpty ||
        updateProvider.hasRunAutoCheck) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final result = await updateProvider.checkForUpdates(
        settings.updateManifestUrl,
        silent: true,
      );
      if (!mounted || !result.hasUpdate) return;
      await UpdateDialog.show(context);
    });
  }

  Future<void> _openAddExpense() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const AddEditExpenseScreen(),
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

  void _jumpToCategoryExpenses(int categoryId) {
    context.read<ExpensesProvider>().filterByCategory(categoryId);
    setState(() => _currentIndex = 0);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    final pages = <Widget>[
      const HomeScreen(),
      const DailyBalanceScreen(),
      ReportsScreen(onCategorySelected: _jumpToCategoryExpenses),
      const FamilyScreen(),
      SettingsScreen(onOpenCategories: _openCategoriesScreen),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_currentIndex]),
        actions: <Widget>[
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
              onPressed: _openAddExpense,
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
