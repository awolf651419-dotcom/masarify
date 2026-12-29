import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:masarify/core/export/export_platform_bridge.dart';
import 'package:masarify/core/notifications/notification_capture_bridge.dart';
import 'package:masarify/core/receipts/receipt_platform_bridge.dart';
import 'package:masarify/core/reminders/reminder_platform_bridge.dart';
import 'package:masarify/core/security/app_lock_service.dart';
import 'package:masarify/core/theme/app_theme.dart';
import 'package:masarify/core/update/app_update_service.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/widget/home_widget_bridge.dart';
import 'package:masarify/data/cloud/cloud_backend_service.dart';
import 'package:masarify/data/repositories/balance_repository.dart';
import 'package:masarify/data/repositories/captured_notification_repository.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/debt_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/family_member_repository.dart';
import 'package:masarify/data/repositories/income_repository.dart';
import 'package:masarify/data/repositories/recurring_expense_repository.dart';
import 'package:masarify/data/repositories/settings_repository.dart';
import 'package:masarify/presentation/screens/app_shell.dart';
import 'package:masarify/presentation/widgets/app_lock_gate.dart';
import 'package:masarify/state/balance_provider.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/debts_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/notification_capture_provider.dart';
import 'package:masarify/state/recurring_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:masarify/state/update_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Root widget wiring repositories, providers, app lock gate, Firebase sync,
/// font scaling, Arabic RTL localization, and Material 3 light/dark themes.
class MasarifyApp extends StatelessWidget {
  const MasarifyApp({
    super.key,
    required this.settingsRepository,
    required this.categoryRepository,
    required this.expenseRepository,
    this._incomeRepository,
    this._familyMemberRepository,
    this._balanceRepository,
    this._recurringRepository,
    this._debtRepository,
    this._capturedNotificationRepository,
    this._notificationCaptureBridge,
    this._cloudService,
    this._securityService,
    this._exportBridge,
    this._reminderBridge,
    this._receiptBridge,
    this._homeWidgetBridge,
    this.updateService,
    this.clock,
  });

  final SettingsRepository settingsRepository;
  final CategoryRepository categoryRepository;
  final ExpenseRepository expenseRepository;
  final IncomeRepository? _incomeRepository;
  final FamilyMemberRepository? _familyMemberRepository;
  final BalanceRepository? _balanceRepository;
  final RecurringExpenseRepository? _recurringRepository;
  final DebtRepository? _debtRepository;
  final CapturedNotificationRepository? _capturedNotificationRepository;
  final NotificationCaptureBridge? _notificationCaptureBridge;
  final CloudBackendService? _cloudService;
  final AppLockService? _securityService;
  final ExportPlatformBridge? _exportBridge;
  final ReminderPlatformBridge? _reminderBridge;
  final ReceiptPlatformBridge? _receiptBridge;
  final HomeWidgetBridge? _homeWidgetBridge;
  final AppUpdateService? updateService;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final incomeRepo = _incomeRepository ?? InMemoryIncomeRepository();
    final memberRepo =
        _familyMemberRepository ?? InMemoryFamilyMemberRepository();
    final balanceRepo = _balanceRepository ?? InMemoryBalanceRepository();
    final recurringRepo =
        _recurringRepository ?? InMemoryRecurringExpenseRepository();
    final debtRepo = _debtRepository ?? InMemoryDebtRepository();
    final capturedNotifRepo = _capturedNotificationRepository ??
        InMemoryCapturedNotificationRepository();
    final notificationCaptureBridge =
        _notificationCaptureBridge ?? MethodChannelNotificationCaptureBridge();
    final cloud = _cloudService ?? InMemoryCloudBackendService();
    final securityService = _securityService ?? AppLockService();
    final exportBridge = _exportBridge ?? MethodChannelExportBridge();
    final reminderBridge = _reminderBridge ?? MethodChannelReminderBridge();
    final receiptBridge = _receiptBridge ?? MethodChannelReceiptBridge();
    final homeWidgetBridge =
        _homeWidgetBridge ?? MethodChannelHomeWidgetBridge();

    return MultiProvider(
      providers: [
        Provider<AppLockService>.value(value: securityService),
        Provider<ExportPlatformBridge>.value(value: exportBridge),
        Provider<ReminderPlatformBridge>.value(value: reminderBridge),
        Provider<ReceiptPlatformBridge>.value(value: receiptBridge),
        Provider<HomeWidgetBridge>.value(value: homeWidgetBridge),
        Provider<NotificationCaptureBridge>.value(
          value: notificationCaptureBridge,
        ),
        ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider(settingsRepository)..load(),
        ),
        ChangeNotifierProvider<CategoriesProvider>(
          create: (_) => CategoriesProvider(categoryRepository)..load(),
        ),
        ChangeNotifierProvider<BalanceProvider>(
          create: (_) => BalanceProvider(balanceRepo, clock: clock)..load(),
        ),
        ChangeNotifierProvider<RecurringProvider>(
          create: (_) =>
              RecurringProvider(recurringRepo, clock: clock)..load(),
        ),
        ChangeNotifierProvider<DebtsProvider>(
          create: (_) => DebtsProvider(debtRepo, clock: clock)..load(),
        ),
        ChangeNotifierProvider<NotificationCaptureProvider>(
          create: (_) => NotificationCaptureProvider(
            capturedNotifRepo,
            notificationCaptureBridge,
            clock: clock,
          ),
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
        ChangeNotifierProxyProvider<ExpensesProvider, IncomesProvider>(
          create: (ctx) {
            final incomes = IncomesProvider(incomeRepo, clock: clock);
            incomes.syncRange(ctx.read<ExpensesProvider>().currentRange);
            return incomes;
          },
          update: (ctx, expenses, previous) {
            final incomes =
                previous ?? IncomesProvider(incomeRepo, clock: clock);
            incomes.syncRange(expenses.currentRange);
            return incomes;
          },
        ),
        ChangeNotifierProxyProvider<SettingsProvider, FamilyProvider>(
          create: (ctx) {
            final fp = FamilyProvider(
              cloudService: cloud,
              memberRepository: memberRepo,
            );
            fp.syncRole(ctx.read<SettingsProvider>().familyRole);
            Future.microtask(fp.initialize);
            return fp;
          },
          update: (ctx, settings, previous) {
            final fp = previous ??
                FamilyProvider(
                  cloudService: cloud,
                  memberRepository: memberRepo,
                );
            fp.syncRole(settings.familyRole);
            return fp;
          },
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) {
          CurrencyFormatter.privacyMode = settings.privacyModeEnabled;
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
              final media = MediaQuery.of(context);
              final effectiveScale =
                  (media.textScaler.scale(1.0) * settings.fontScale)
                      .clamp(0.8, 1.5);
              return MediaQuery(
                data: media.copyWith(
                  textScaler: TextScaler.linear(effectiveScale),
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
            home: const AppLockGate(child: AppShell()),
          );
        },
      ),
    );
  }
}
