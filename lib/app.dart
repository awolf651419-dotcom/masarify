import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/theme/app_theme.dart';
import 'package:masarify/core/update/app_update_service.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/settings_repository.dart';
import 'package:masarify/presentation/screens/app_shell.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:masarify/state/update_provider.dart';
import 'package:provider/provider.dart';

/// Root widget wiring repositories, providers, Arabic RTL localization,
/// and Material 3 light/dark themes.
class MasarifyApp extends StatelessWidget {
  const MasarifyApp({
    super.key,
    required this.settingsRepository,
    required this.categoryRepository,
    required this.expenseRepository,
    this.updateService,
    this.clock,
  });

  final SettingsRepository settingsRepository;
  final CategoryRepository categoryRepository;
  final ExpenseRepository expenseRepository;
  final AppUpdateService? updateService;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider(settingsRepository)..load(),
        ),
        ChangeNotifierProvider<CategoriesProvider>(
          create: (_) => CategoriesProvider(categoryRepository)..load(),
        ),
        ChangeNotifierProvider<UpdateProvider>(
          create: (_) =>
              UpdateProvider(service: updateService)..loadInstalledInfo(),
        ),
        ChangeNotifierProxyProvider2<SettingsProvider, CategoriesProvider,
            ExpensesProvider>(
          create: (ctx) {
            final settings = ctx.read<SettingsProvider>();
            final categories = ctx.read<CategoriesProvider>();
            final expenses = ExpensesProvider(
              expenseRepository,
              clock: clock,
              initialMonthStartDay: settings.monthStartDay,
              initialWeekStartDay: settings.weekStartDay,
            );
            expenses.onExpensesChanged = () => categories.refreshCounts();
            expenses.onBackupRestored = () => categories.load();
            Future.microtask(expenses.loadExpenses);
            return expenses;
          },
          update: (ctx, settings, categories, previous) {
            final expenses = previous ??
                ExpensesProvider(
                  expenseRepository,
                  clock: clock,
                  initialMonthStartDay: settings.monthStartDay,
                  initialWeekStartDay: settings.weekStartDay,
                );
            expenses.onExpensesChanged = () => categories.refreshCounts();
            expenses.onBackupRestored = () => categories.load();
            expenses.syncSettings(
              monthStartDay: settings.monthStartDay,
              weekStartDay: settings.weekStartDay,
            );
            expenses.syncCategories(categories.byId);
            return expenses;
          },
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) {
          return MaterialApp(
            title: 'مصاريفي',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: settings.themeMode,
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[
              Locale('ar'),
              Locale('en'),
            ],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              return Directionality(
                textDirection: TextDirection.rtl,
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const AppShell(),
          );
        },
      ),
    );
  }
}
