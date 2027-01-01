import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/app.dart';
import 'package:masarify/core/export/export_platform_bridge.dart';
import 'package:masarify/core/notifications/notification_capture_bridge.dart';
import 'package:masarify/core/receipts/receipt_platform_bridge.dart';
import 'package:masarify/core/reminders/reminder_platform_bridge.dart';
import 'package:masarify/core/security/app_lock_service.dart';
import 'package:masarify/core/update/app_update_service.dart';
import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/core/update/update_platform_bridge.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/widget/home_widget_bridge.dart';
import 'package:masarify/data/cloud/cloud_backend_service.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:masarify/data/models/debt_model.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';
import 'package:masarify/data/repositories/balance_repository.dart';
import 'package:masarify/data/repositories/captured_notification_repository.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/debt_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/family_member_repository.dart';
import 'package:masarify/data/repositories/income_repository.dart';
import 'package:masarify/data/repositories/recurring_expense_repository.dart';
import 'package:masarify/data/repositories/settings_repository.dart';
import 'package:masarify/presentation/screens/add_edit_expense_screen.dart';
import 'package:masarify/presentation/screens/daily_balance_screen.dart';
import 'package:masarify/presentation/screens/member_detail_screen.dart';
import 'package:masarify/presentation/screens/recurring_expenses_screen.dart';
import 'package:masarify/presentation/screens/settings_screen.dart';

Widget _buildTestApp({
  Key? key,
  DateTime? fixedNow,
  InMemorySettingsRepository? settingsRepoOverride,
  AppSettings? initialSettings,
  InMemoryExpenseRepository? expenseRepoOverride,
  InMemoryCategoryRepository? categoryRepoOverride,
  InMemoryIncomeRepository? incomeRepoOverride,
  InMemoryFamilyMemberRepository? familyMemberRepoOverride,
  InMemoryBalanceRepository? balanceRepoOverride,
  InMemoryRecurringExpenseRepository? recurringRepoOverride,
  InMemoryDebtRepository? debtRepoOverride,
  InMemoryCapturedNotificationRepository? capturedNotifRepoOverride,
  NotificationCaptureBridge? notificationCaptureBridgeOverride,
  InMemoryCloudBackendService? cloudServiceOverride,
  AppLockService? securityServiceOverride,
  ExportPlatformBridge? exportBridgeOverride,
  ReminderPlatformBridge? reminderBridgeOverride,
  ReceiptPlatformBridge? receiptBridgeOverride,
  HomeWidgetBridge? homeWidgetBridgeOverride,
  AppUpdateService? updateService,
}) {
  CurrencyFormatter.privacyMode = false;
  final settingsRepo = settingsRepoOverride ??
      InMemorySettingsRepository(
        initial: initialSettings ??
            const AppSettings(
              autoCheckUpdates: false,
              updateManifestUrl: '',
            ),
      );
  final expenseRepo = expenseRepoOverride ?? InMemoryExpenseRepository();
  final categoryRepo = categoryRepoOverride ??
      InMemoryCategoryRepository(
        expenseCounter: expenseRepo.countForCategory,
        onReassignExpenses: expenseRepo.reassignCategory,
      );
  expenseRepo.categoriesProvider = () => categoryRepo.currentItems;
  expenseRepo.onRestoreCategories = categoryRepo.replaceAll;

  return MasarifyApp(
    key: key,
    settingsRepository: settingsRepo,
    categoryRepository: categoryRepo,
    expenseRepository: expenseRepo,
    incomeRepository: incomeRepoOverride ?? InMemoryIncomeRepository(),
    familyMemberRepository:
        familyMemberRepoOverride ?? InMemoryFamilyMemberRepository(),
    balanceRepository: balanceRepoOverride ?? InMemoryBalanceRepository(),
    recurringRepository:
        recurringRepoOverride ?? InMemoryRecurringExpenseRepository(),
    debtRepository: debtRepoOverride ?? InMemoryDebtRepository(),
    capturedNotificationRepository:
        capturedNotifRepoOverride ?? InMemoryCapturedNotificationRepository(),
    notificationCaptureBridge:
        notificationCaptureBridgeOverride ?? FakeNotificationCaptureBridge(),
    cloudService: cloudServiceOverride ?? InMemoryCloudBackendService(),
    securityService:
        securityServiceOverride ?? AppLockService(bridge: FakeSecurityBridge()),
    exportBridge: exportBridgeOverride ?? FakeExportPlatformBridge(),
    reminderBridge: reminderBridgeOverride ?? FakeReminderPlatformBridge(),
    receiptBridge: receiptBridgeOverride ?? FakeReceiptPlatformBridge(),
    homeWidgetBridge: homeWidgetBridgeOverride ?? FakeHomeWidgetBridge(),
    updateService: updateService,
    clock: () => fixedNow ?? DateTime.now(),
  );
}

void main() {
  testWidgets(
    'end-to-end flow: calculator expense, search, period switching, category add, month start day, and dark mode',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      // 1. Verify Arabic RTL home & FAB
      expect(find.text('مصاريفي'), findsWidgets);
      expect(find.text('شهري'), findsOneWidget);
      expect(find.byKey(const Key('fab_add_expense')), findsOneWidget);

      // 2. Add an expense using the built-in calculator: 25 + 15 + 10 = 50
      await tester.tap(find.byKey(const Key('fab_add_expense')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('toggle_calculator_button')));
      await tester.pumpAndSettle();

      for (final key in <String>[
        'calc_key_2',
        'calc_key_5',
        'calc_key_+',
        'calc_key_1',
        'calc_key_5',
        'calc_key_+',
        'calc_key_1',
        'calc_key_0',
      ]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pump();
      }

      expect(find.text('25 + 15 + 10'), findsOneWidget);
      expect(find.textContaining('= 50 ج.م'), findsOneWidget);

      await tester.tap(find.byKey(const Key('calc_key_apply')));
      await tester.pumpAndSettle();

      // Select "أكل" category
      await tester.ensureVisible(find.byKey(const Key('cat_chip_أكل')));
      await tester.tap(find.byKey(const Key('cat_chip_أكل')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('expense_title_field')),
        'غداء ومواصلات',
      );
      await tester.ensureVisible(find.byKey(const Key('save_expense_button')));
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      // Verify expense & expression appear on Home
      expect(find.text('غداء ومواصلات'), findsOneWidget);
      expect(find.text('25 + 15 + 10'), findsOneWidget);
      expect(find.text('50 ج.م'), findsWidgets);

      // 3. Arabic-normalized search ("اكل" matches "أكل")
      await tester.enterText(
        find.byKey(const Key('search_expenses_field')),
        'اكل',
      );
      await tester.pumpAndSettle();
      expect(find.text('غداء ومواصلات'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('search_expenses_field')),
        'باقه',
      );
      await tester.pumpAndSettle();
      expect(find.text('لا توجد مصروفات مطابقة للبحث أو الفلتر'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('search_expenses_field')), '');
      await tester.pumpAndSettle();

      // 4. Switch periods (يومي / أسبوعي / سنوي / شهري)
      await tester.tap(find.text('يومي'));
      await tester.pumpAndSettle();
      expect(find.text('غداء ومواصلات'), findsOneWidget);

      await tester.tap(find.text('أسبوعي'));
      await tester.pumpAndSettle();
      expect(find.text('غداء ومواصلات'), findsOneWidget);

      await tester.tap(find.text('سنوي'));
      await tester.pumpAndSettle();
      expect(find.text('${DateTime.now().year}'), findsOneWidget);

      await tester.tap(find.text('شهري'));
      await tester.pumpAndSettle();

      // 5. Add a custom category via AppBar Categories shortcut
      await tester.tap(find.byKey(const Key('appbar_categories_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_category_screen_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('category_name_field')),
        'صيدلية',
      );
      await tester.tap(find.byKey(const Key('save_category_button')));
      await tester.pumpAndSettle();
      expect(find.text('صيدلية'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // 6. Change month start day in Settings to 25
      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('setting_month_start_tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('month_day_25')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_month_start_button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('يبدأ يوم 25'), findsOneWidget);

      // Verify Home shows the updated monthly cycle badge
      await tester.tap(find.text('المصروفات'));
      await tester.pumpAndSettle();
      expect(find.text('يبدأ الشهر يوم 25'), findsOneWidget);

      // 7. Toggle Dark Mode via AppBar quick button
      final beforeMaterial = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(beforeMaterial.themeMode, ThemeMode.system);
      await tester.tap(find.byKey(const Key('appbar_theme_toggle')));
      await tester.pumpAndSettle();
      final afterMaterial = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(afterMaterial.themeMode, ThemeMode.dark);
    },
  );

  testWidgets(
    'settings OTA updater hides GitHub URL from UI while checking updates and displaying UpdateDialog',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeBridge = FakeUpdatePlatformBridge(
        appInfo: const InstalledAppInfo(
          versionName: '1.1.0',
          versionCode: 2,
          supportedAbis: <String>['arm64-v8a'],
        ),
      );
      final fakeService = _FakeAppUpdateService(bridge: fakeBridge);

      await tester.pumpWidget(
        _buildTestApp(
          updateService: fakeService,
          fixedNow: DateTime(2026, 12, 26, 15, 0),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();

      // Scroll down to OTA Updates section inside SettingsScreen.
      final settingsScrollable = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('setting_check_updates_tile')),
        250,
        scrollable: settingsScrollable.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('setting_check_updates_tile')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('setting_update_url_tile')), findsNothing);
      final visibleTexts = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Text),
            ),
          )
          .map((t) => (t.data ?? '').toLowerCase());
      expect(visibleTexts.any((s) => s.contains('github')), isFalse);

      await tester.tap(find.byKey(const Key('setting_check_updates_tile')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('update_dialog')), findsOneWidget);
      expect(find.textContaining('v1.2.0'), findsWidgets);
      expect(find.textContaining('ميزة الميزانية الشهرية'), findsOneWidget);
      expect(
        find.byKey(const Key('start_update_download_button')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'font scaling increases/decreases and all tabs render cleanly at 1.30x without overflow',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();

      final settingsScrollable = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('font_scale_increase')),
        200,
        scrollable: settingsScrollable.first,
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('font_scale_value_text'))).data,
        '100%',
      );

      await tester.tap(find.byKey(const Key('font_scale_increase')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('font_scale_value_text'))).data,
        '105%',
      );

      await tester.tap(find.byKey(const Key('font_scale_decrease')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('font_scale_value_text'))).data,
        '100%',
      );

      await tester.ensureVisible(find.text('كبير جداً'));
      await tester.tap(find.text('كبير جداً'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('font_scale_value_text'))).data,
        '130%',
      );
      expect(tester.takeException(), isNull);

      for (final tabLabel in <String>[
        'المصروفات',
        'الرصيد',
        'التقارير',
        'الأسرة',
        'الإعدادات',
      ]) {
        await tester.tap(find.text(tabLabel).last);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Unexpected overflow/exception on tab $tabLabel at 1.30x font scale',
        );
        if (tabLabel == 'الرصيد') {
          for (final subKey in <String>[
            'balance_subtab_record',
            'balance_subtab_charts',
            'balance_subtab_accounts',
          ]) {
            await tester.tap(find.byKey(Key(subKey)));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Unexpected overflow/exception on DailyBalance subtab $subKey at 1.30x',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'categories can be reordered with up/down arrow buttons',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final expenseRepo = InMemoryExpenseRepository();
      final categoryRepo = InMemoryCategoryRepository(
        expenseCounter: expenseRepo.countForCategory,
        onReassignExpenses: expenseRepo.reassignCategory,
      );

      await tester.pumpWidget(
        _buildTestApp(
          expenseRepoOverride: expenseRepo,
          categoryRepoOverride: categoryRepo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('appbar_categories_button')));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('مواصلات')).dy,
        lessThan(tester.getTopLeft(find.text('أكل')).dy),
      );

      await tester.tap(find.byKey(const Key('cat_down_مواصلات')));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('أكل')).dy,
        lessThan(tester.getTopLeft(find.text('مواصلات')).dy),
      );
      final afterDown = await categoryRepo.getAll();
      expect(afterDown[0].name, 'أكل');
      expect(afterDown[1].name, 'مواصلات');

      await tester.tap(find.byKey(const Key('cat_up_مواصلات')));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('مواصلات')).dy,
        lessThan(tester.getTopLeft(find.text('أكل')).dy),
      );
      final afterUp = await categoryRepo.getAll();
      expect(afterUp[0].name, 'مواصلات');
      expect(afterUp[1].name, 'أكل');
    },
  );

  testWidgets(
    'income ledger adds salary and bonus, showing total balance and days pace on Home and Reports',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final expenseRepo = InMemoryExpenseRepository();
      final now = DateTime.now();
      await expenseRepo.insert(
        ExpenseModel(
          amount: 1200,
          categoryId: 2,
          title: 'مشتريات البيت',
          date: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await tester.pumpWidget(_buildTestApp(expenseRepoOverride: expenseRepo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_income_ledger_button')));
      await tester.pumpAndSettle();

      // Add Salary = 5000
      await tester.tap(find.byKey(const Key('income_type_salary')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('income_amount_field')),
        '5000',
      );
      await tester.tap(find.byKey(const Key('add_income_button')));
      await tester.pumpAndSettle();

      // Add Bonus = 1000
      await tester.tap(find.byKey(const Key('income_type_bonus')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('income_amount_field')),
        '1000',
      );
      await tester.tap(find.byKey(const Key('add_income_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('6,000 ج.م'), findsWidgets);

      // Dismiss bottom sheet by tapping the barrier above it.
      await tester.tapAt(const Offset(200, 24));
      await tester.pumpAndSettle();

      expect(find.textContaining('6,000 ج.م'), findsWidgets);
      expect(find.textContaining('4,800 ج.م'), findsWidgets);
      expect(find.textContaining('صُرف'), findsOneWidget);

      // Check Reports card.
      await tester.tap(find.text('التقارير'));
      await tester.pumpAndSettle();
      expect(find.text('ملخص الرصيد ونسبة الصرف على الأيام'), findsOneWidget);
      expect(find.textContaining('6,000 ج.م'), findsWidgets);
    },
  );

  testWidgets(
    'family tab: father creates join code, adds local member, and sees live synced wife expense',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cloud = InMemoryCloudBackendService();
      await tester.pumpWidget(_buildTestApp(cloudServiceOverride: cloud));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الأسرة'));
      await tester.pumpAndSettle();

      // Create family group as Father (auto signs in via InMemoryCloudBackendService).
      await tester.tap(find.byKey(const Key('create_family_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      final joinCodeWidget =
          tester.widget<Text>(find.byKey(const Key('family_join_code_text')));
      final joinCode = joinCodeWidget.data!;
      expect(joinCode.length, 8);
      final fatherUser = cloud.currentUser!;

      // Add a local member and open their detail screen.
      await tester.tap(find.byKey(const Key('add_local_member_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('local_member_name_field')),
        'عمر',
      );
      await tester.tap(find.byKey(const Key('save_local_member_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('member_card_عمر')), findsOneWidget);

      await tester.tap(find.byKey(const Key('member_card_عمر')));
      await tester.pumpAndSettle();
      expect(find.byType(MemberDetailScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Simulate Wife joining using the generated join code and logging an expense.
      const wifeUser = CloudUser(
        uid: 'wife-uid',
        email: 'wife@example.com',
        displayName: 'سارة',
      );
      cloud.setActiveUser(wifeUser);
      await tester.pumpAndSettle();

      final joined = await cloud.joinFamilyByCode(
        code: joinCode,
        memberName: 'سارة',
        role: FamilyRole.wife,
      );
      final now = DateTime.now();
      await cloud.pushFamilyExpense(
        FamilyExpenseEntry(
          id: 'wife_exp_1',
          familyId: joined.id,
          memberUid: wifeUser.uid,
          memberName: 'سارة',
          memberRole: FamilyRole.wife.key,
          amount: 180,
          categoryName: 'أكل',
          categoryIconKey: 'food',
          categoryColorValue: 0xFFEA580C,
          title: 'سوبر ماركت',
          date: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Switch back to Father; authStateChanges refreshes family and live streams.
      cloud.setActiveUser(fatherUser);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('member_card_سارة')), findsOneWidget);
      expect(find.textContaining('180 ج.م'), findsWidgets);

      await tester.tap(find.byKey(const Key('member_card_سارة')));
      await tester.pumpAndSettle();
      expect(find.text('سوبر ماركت'), findsOneWidget);
      expect(find.text('أكل (1)'), findsOneWidget);
    },
  );

  testWidgets(
    'settings Google Cloud backup uploads snapshot and restores deleted expense',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cloud = InMemoryCloudBackendService();
      final expenseRepo = InMemoryExpenseRepository();
      final now = DateTime.now();
      final seeded = await expenseRepo.insert(
        ExpenseModel(
          amount: 320,
          categoryId: 4,
          title: 'فاتورة كهرباء',
          date: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          cloudServiceOverride: cloud,
          expenseRepoOverride: expenseRepo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('فاتورة كهرباء'), findsOneWidget);

      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();

      final settingsScrollable = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('cloud_backup_signin_tile')),
        200,
        scrollable: settingsScrollable.first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('cloud_backup_signin_tile')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('cloud_backup_upload_tile')),
        200,
        scrollable: settingsScrollable.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cloud_backup_upload_tile')));
      await tester.pumpAndSettle();

      final backups = await cloud.listBackups();
      expect(backups.length, 1);

      // Delete the local expense before restoring from Google Cloud backup.
      await expenseRepo.delete(seeded.id!);

      await tester.ensureVisible(
        find.byKey(const Key('cloud_backup_list_tile')),
      );
      await tester.tap(find.byKey(const Key('cloud_backup_list_tile')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(Key('restore_cloud_backup_${backups.first.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_restore_cloud_backup')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('المصروفات'));
      await tester.pumpAndSettle();
      expect(find.text('فاتورة كهرباء'), findsOneWidget);
      expect(find.text('320 ج.م'), findsWidgets);
    },
  );

  testWidgets(
    'daily balance tab: signed point balance, credit card debt calculation, save, reorder/add account, and same-week charts',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixedNow = DateTime(2026, 12, 12);
      final seededSnapshots = <DailyBalanceSnapshot>[
        DailyBalanceSnapshot(
          dateKey: '2026-10-10',
          date: DateTime(2026, 10, 10),
          createdAt: DateTime(2026, 10, 10),
          updatedAt: DateTime(2026, 10, 10),
          entries: const <DailyBalanceEntry>[
            DailyBalanceEntry(
              accountId: 1,
              accountNameSnapshot: 'حساب البنك الأهلي',
              kindSnapshot: BalanceAccountKind.asset,
              amount: 12000,
            ),
            DailyBalanceEntry(
              accountId: 11,
              accountNameSnapshot: 'فيزا المشتريات (المتاح للشراء)',
              kindSnapshot: BalanceAccountKind.creditCard,
              amount: 46000,
              creditLimitSnapshot: 50000,
            ),
          ],
        ),
        DailyBalanceSnapshot(
          dateKey: '2026-11-11',
          date: DateTime(2026, 11, 11),
          createdAt: DateTime(2026, 11, 11),
          updatedAt: DateTime(2026, 11, 11),
          entries: const <DailyBalanceEntry>[
            DailyBalanceEntry(
              accountId: 1,
              accountNameSnapshot: 'حساب البنك الأهلي',
              kindSnapshot: BalanceAccountKind.asset,
              amount: 18000,
            ),
            DailyBalanceEntry(
              accountId: 11,
              accountNameSnapshot: 'فيزا المشتريات (المتاح للشراء)',
              kindSnapshot: BalanceAccountKind.creditCard,
              amount: 45000,
              creditLimitSnapshot: 50000,
            ),
          ],
        ),
      ];
      final balanceRepo = InMemoryBalanceRepository(
        initialSnapshots: seededSnapshots,
      );

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: fixedNow,
          balanceRepoOverride: balanceRepo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرصيد'));
      await tester.pumpAndSettle();
      expect(find.byType(DailyBalanceScreen), findsOneWidget);

      final recordListScroll = find.descendant(
        of: find.byType(DailyBalanceScreen),
        matching: find.byType(Scrollable),
      );

      // Bank account (id 1) = 10000
      await tester.enterText(
        find.byKey(const Key('balance_amount_field_1')),
        '10000',
      );
      await tester.pump();

      // Scroll to رصيد النقطة (id 10), toggle negative sign, enter 500 (-500)
      await tester.scrollUntilVisible(
        find.byKey(const Key('toggle_sign_account_10')),
        250,
        scrollable: recordListScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('toggle_sign_account_10')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('toggle_sign_account_10')));
      await tester.enterText(
        find.byKey(const Key('balance_amount_field_10')),
        '500',
      );
      await tester.pump();

      // Scroll to فيزا المشتريات (id 11), set limit=50000 and available=42000 -> debt=8000
      await tester.scrollUntilVisible(
        find.byKey(const Key('card_available_field_11')),
        250,
        scrollable: recordListScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('card_available_field_11')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('card_limit_field_11')),
        '50000',
      );
      await tester.enterText(
        find.byKey(const Key('card_available_field_11')),
        '42000',
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('card_debt_box_11')),
          matching: find.text('8,000 ج.م'),
        ),
        findsOneWidget,
      );

      // Scroll to save button & save
      await tester.scrollUntilVisible(
        find.byKey(const Key('save_daily_balance_button')),
        250,
        scrollable: recordListScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_daily_balance_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_daily_balance_button')));
      await tester.pumpAndSettle();

      // Verify saved snapshot totals in repo (withoutCard = 10000 - 500 = 9500, debt = 8000, net = 1500)
      final saved = await balanceRepo.getSnapshotByDateKey('2026-12-12');
      expect(saved, isNotNull);
      expect(saved!.totalWithoutCreditCard, 9500);
      expect(saved.totalCreditCardDebt, 8000);
      expect(saved.finalNetTotal, 1500);

      // Jump to Charts & verify Daily Line + Same Week Comparison + Distribution
      await tester.tap(find.byKey(const Key('balance_subtab_charts')));
      await tester.pumpAndSettle();
      expect(find.text('مخطط الرصيد على الأيام'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('نفس الأسبوع'));
      await tester.pumpAndSettle();
      expect(find.text('تقييم نفس الأسبوع في أشهر مختلفة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('compare_week_2')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('التوزيع'));
      await tester.pumpAndSettle();
      expect(find.textContaining('توزيع الأرصدة'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Jump to Accounts sub-tab, reorder, and add a new account
      await tester.tap(find.byKey(const Key('balance_subtab_accounts')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('balance_acc_down_حساب البنك الأهلي')));
      await tester.pumpAndSettle();
      final afterReorder = await balanceRepo.getAccounts();
      expect(afterReorder[0].name, 'حساب بنك القاهرة');
      expect(afterReorder[1].name, 'حساب البنك الأهلي');

      await tester.tap(find.byKey(const Key('add_balance_account_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('balance_account_name_field')),
        'ذهب',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_balance_account_button')),
      );
      await tester.tap(find.byKey(const Key('save_balance_account_button')));
      await tester.pumpAndSettle();

      final accountsScroll = find.descendant(
        of: find.byKey(const ValueKey<String>('balance_accounts_view')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('ذهب'),
        250,
        scrollable: accountsScroll.first,
      );
      expect(find.text('ذهب'), findsOneWidget);
    },
  );

  testWidgets(
    'app lock: enable PIN and biometric in Settings, re-pump locked app, reject wrong PIN, unlock with PIN & biometric',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final settingsRepo = InMemorySettingsRepository(
        initial: const AppSettings(autoCheckUpdates: false),
      );
      final fakeBio = FakeSecurityBridge(
        biometricsAvailable: true,
        authenticateResult: true,
      );
      final lockService = AppLockService(bridge: fakeBio);

      await tester.pumpWidget(
        _buildTestApp(
          settingsRepoOverride: settingsRepo,
          securityServiceOverride: lockService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();

      final settingsScroll = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('setting_app_lock_switch')),
        250,
        scrollable: settingsScroll.first,
      );
      await tester.pumpAndSettle();

      // Enable PIN lock (enter 2468 twice).
      await tester.tap(find.byKey(const Key('setting_app_lock_switch')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('pin_setup_field')), '2468');
      await tester.tap(find.byKey(const Key('pin_confirm_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('pin_setup_field')), '2468');
      await tester.tap(find.byKey(const Key('pin_confirm_button')));
      await tester.pumpAndSettle();

      final savedAfterPin = await settingsRepo.load();
      expect(savedAfterPin.appLockEnabled, isTrue);
      expect(savedAfterPin.hasAppLockPin, isTrue);

      // Enable biometric unlock.
      await tester.ensureVisible(find.byKey(const Key('setting_biometric_switch')));
      await tester.tap(find.byKey(const Key('setting_biometric_switch')));
      await tester.pumpAndSettle();
      final savedAfterBio = await settingsRepo.load();
      expect(savedAfterBio.appLockBiometricEnabled, isTrue);

      // Re-pump fresh app with initial bio prompt returning false so PIN UI stays visible.
      fakeBio.authenticateResult = false;
      await tester.pumpWidget(
        _buildTestApp(
          key: UniqueKey(),
          settingsRepoOverride: settingsRepo,
          securityServiceOverride: lockService,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_lock_screen')), findsOneWidget);

      // Wrong PIN shows error.
      for (final d in <String>['1', '1', '1', '1']) {
        await tester.tap(find.byKey(Key('lock_key_$d')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('lock_submit_pin_button')));
      await tester.pumpAndSettle();
      expect(find.text('الرمز السري غير صحيح، حاول مرة أخرى'), findsOneWidget);

      // Correct PIN unlocks app.
      for (final d in <String>['2', '4', '6', '8']) {
        await tester.tap(find.byKey(Key('lock_key_$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_lock_screen')), findsNothing);
      expect(find.byKey(const Key('fab_add_expense')), findsOneWidget);

      // Re-pump fresh app & unlock using biometric button tap.
      fakeBio.authenticateResult = false;
      await tester.pumpWidget(
        _buildTestApp(
          key: UniqueKey(),
          settingsRepoOverride: settingsRepo,
          securityServiceOverride: lockService,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_lock_screen')), findsOneWidget);

      fakeBio.authenticateResult = true;
      await tester.tap(find.byKey(const Key('lock_biometric_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_lock_screen')), findsNothing);
    },
  );

  testWidgets(
    'daily balance v4 upgrades: reminder banner, reconciliation quick log, family sync, obligations, goal/ROI, and CSV/PDF export',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixedNow = DateTime(2026, 12, 12, 22, 0);
      final expenseRepo = InMemoryExpenseRepository();
      await expenseRepo.insert(
        ExpenseModel(
          amount: 500,
          categoryId: 2,
          title: 'مصاريف يومية',
          date: fixedNow,
          createdAt: fixedNow,
          updatedAt: fixedNow,
        ),
      );

      final memberRepo = InMemoryFamilyMemberRepository();
      await memberRepo.insert(
        FamilyMemberLocal(
          name: 'سارة',
          role: FamilyRole.wife,
          monthlyAllowance: 3000,
          createdAt: fixedNow,
        ),
      );

      final balanceRepo = InMemoryBalanceRepository(
        initialSnapshots: <DailyBalanceSnapshot>[
          DailyBalanceSnapshot(
            dateKey: '2026-12-10',
            date: DateTime(2026, 12, 10),
            createdAt: DateTime(2026, 12, 10),
            updatedAt: DateTime(2026, 12, 10),
            entries: const <DailyBalanceEntry>[
              DailyBalanceEntry(
                accountId: 1,
                accountNameSnapshot: 'حساب البنك الأهلي',
                kindSnapshot: BalanceAccountKind.asset,
                amount: 10000,
              ),
              DailyBalanceEntry(
                accountId: 11,
                accountNameSnapshot: 'فيزا المشتريات (المتاح للشراء)',
                kindSnapshot: BalanceAccountKind.creditCard,
                amount: 50000,
                creditLimitSnapshot: 50000,
              ),
            ],
          ),
        ],
      );

      // Configure Thndr goal + ROI and Credit Card statement/due dates.
      final accounts = await balanceRepo.getAccounts();
      final thndr = accounts.firstWhere((a) => a.name == 'استثمار ثندر');
      final card = accounts.firstWhere((a) => a.isCreditCard);
      await balanceRepo.updateAccount(
        thndr.copyWith(
          targetAmount: 50000,
          targetDate: DateTime(2027, 6, 12),
          investedCapital: 10000,
        ),
      );
      await balanceRepo.updateAccount(
        card.copyWith(
          creditLimit: 50000,
          statementDay: 20,
          dueDay: 15,
        ),
      );

      final fakeExport = FakeExportPlatformBridge();
      final fakeReminder = FakeReminderPlatformBridge();

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: fixedNow,
          initialSettings: const AppSettings(
            autoCheckUpdates: false,
            dailyBalanceReminderEnabled: true,
            dailyBalanceReminderHour: 0,
            dailyBalanceReminderMinute: 0,
          ),
          expenseRepoOverride: expenseRepo,
          familyMemberRepoOverride: memberRepo,
          balanceRepoOverride: balanceRepo,
          exportBridgeOverride: fakeExport,
          reminderBridgeOverride: fakeReminder,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرصيد'));
      await tester.pumpAndSettle();

      // Reminder banner (#6) and Obligations card (#3) appear.
      expect(find.byKey(const Key('daily_balance_reminder_banner')), findsOneWidget);
      expect(find.byKey(const Key('upcoming_obligations_card')), findsOneWidget);

      final recordScroll = find.descendant(
        of: find.byKey(const ValueKey<String>('balance_record_view')),
        matching: find.byType(Scrollable),
      );

      // Family auto-sync (#2) pre-filled 3000; Bank=6000 + Family=3000 + CardAvail=50000/50000 -> net=9000
      await tester.scrollUntilVisible(
        find.byKey(const Key('balance_amount_field_1')),
        200,
        scrollable: recordScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('balance_amount_field_1')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('balance_amount_field_1')),
        '6000',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('card_available_field_11')),
        250,
        scrollable: recordScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('card_available_field_11')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('card_available_field_11')),
        '50000',
      );
      await tester.pumpAndSettle();

      // Scroll back up to verify Reconciliation card (#1): delta=-1000, expense=500 -> missing 500!
      await tester.scrollUntilVisible(
        find.byKey(const Key('reconciliation_card')),
        -250,
        scrollable: recordScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('reconcile_log_expense_button')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('500 ج.م'), findsWidgets);
      expect(find.byKey(const Key('reconcile_log_expense_button')), findsOneWidget);

      // Quick log missing expense opens pre-filled AddEditExpenseScreen.
      await tester.tap(find.byKey(const Key('reconcile_log_expense_button')));
      await tester.pumpAndSettle();
      expect(find.byType(AddEditExpenseScreen), findsOneWidget);
      expect(find.text('فرق جرد يومي'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Scroll to Thndr account and verify goal progress + ROI (#4).
      await tester.scrollUntilVisible(
        find.byKey(Key('balance_amount_field_${thndr.id}')),
        250,
        scrollable: recordScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(Key('balance_amount_field_${thndr.id}')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(Key('balance_amount_field_${thndr.id}')),
        '12000',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(Key('goal_progress_${thndr.id}')), findsOneWidget);
      expect(find.byKey(Key('investment_roi_${thndr.id}')), findsOneWidget);
      expect(find.textContaining('+20.0%'), findsOneWidget);

      // Export CSV & PDF (#6) from Charts sub-tab.
      await tester.tap(find.byKey(const Key('balance_subtab_charts')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_balance_report_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_csv_button')));
      await tester.pumpAndSettle();
      expect(fakeExport.lastSharedContent, isNotNull);
      expect(fakeExport.lastSharedContent!.startsWith('\uFEFF'), isTrue);

      await tester.tap(find.byKey(const Key('export_balance_report_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_pdf_button')));
      await tester.pumpAndSettle();
      expect(fakeExport.lastPdfHtml, isNotNull);
      expect(fakeExport.lastPdfHtml!, contains('dir="rtl"'));

      // Toggle Daily Reminder off in Settings (#6).
      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      final settingsScroll = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('setting_daily_reminder_switch')),
        250,
        scrollable: settingsScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('setting_daily_reminder_switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('setting_daily_reminder_switch')));
      await tester.pumpAndSettle();
      expect(fakeReminder.cancelCalls, 1);
    },
  );

  testWidgets(
    'privacy mode masks displayed totals while keeping search active',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final expenseRepo = InMemoryExpenseRepository();
      final categoryRepo = InMemoryCategoryRepository(
        expenseCounter: expenseRepo.countForCategory,
        onReassignExpenses: expenseRepo.reassignCategory,
      );
      expenseRepo.categoriesProvider = () => categoryRepo.currentItems;
      final now = DateTime(2026, 12, 26, 12, 0);
      await expenseRepo.insert(
        ExpenseModel(
          amount: 250,
          categoryId: 2, // أكل
          title: 'عشاء عائلي',
          date: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: now,
          expenseRepoOverride: expenseRepo,
          categoryRepoOverride: categoryRepo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('250 ج.م'), findsWidgets);
      await tester.tap(find.byKey(const Key('appbar_privacy_toggle')));
      await tester.pumpAndSettle();

      expect(find.text('•••• ج.م'), findsWidgets);
      expect(find.text('250 ج.م'), findsNothing);

      // Search still matches real text/numbers under privacy mode.
      await tester.enterText(
        find.byKey(const Key('search_expenses_field')),
        'عشاء',
      );
      await tester.pumpAndSettle();
      expect(find.text('عشاء عائلي'), findsOneWidget);

      await tester.tap(find.byKey(const Key('appbar_privacy_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('250 ج.م'), findsWidgets);
    },
  );

  testWidgets(
    'category monthly budget shows 80%/100% alert card on Home and progress in Reports',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final today = DateTime.now();
      final now = DateTime(today.year, today.month, today.day, 12, 0);
      await tester.pumpWidget(_buildTestApp(fixedNow: now));
      await tester.pumpAndSettle();

      // Edit "أكل" category to set monthly budget = 100
      await tester.tap(find.byKey(const Key('appbar_categories_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أكل'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('category_budget_field')),
        '100',
      );
      await tester.tap(find.byKey(const Key('save_category_button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('سقف: 100 ج.م'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Add an expense of 90 in "أكل" (90% -> warning80)
      await tester.tap(find.byKey(const Key('fab_add_expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense_amount_field')), '90');
      await tester.ensureVisible(find.byKey(const Key('cat_chip_أكل')));
      await tester.tap(find.byKey(const Key('cat_chip_أكل')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_expense_button')));
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('category_budget_alerts_card')), findsOneWidget);
      expect(find.textContaining('أكل (اقتربت من السقف)'), findsOneWidget);

      await tester.tap(find.text('التقارير'));
      await tester.pumpAndSettle();
      final reportsScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.textContaining('الميزانية: 90 ج.م / 100 ج.م'),
        250,
        scrollable: reportsScroll.first,
      );
      expect(find.textContaining('الميزانية: 90 ج.م / 100 ج.م'), findsOneWidget);
      expect(find.textContaining('تحذير (90%)'), findsOneWidget);
    },
  );

  testWidgets(
    'recurring expenses auto-log overdue rule, confirm manual due item, and add new rule',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime(2026, 12, 26, 12, 0);
      final recurringRepo = InMemoryRecurringExpenseRepository(
        initialItems: <RecurringExpenseModel>[
          RecurringExpenseModel(
            id: 1,
            title: 'باقة نت تلقائي',
            amount: 200,
            categoryId: 3, // باقة
            frequency: RecurrenceFrequency.monthly,
            dayOfMonth: 25,
            autoLog: true,
            nextDueDate: DateTime(2026, 12, 25),
            createdAt: DateTime(2026, 11, 25),
          ),
          RecurringExpenseModel(
            id: 2,
            title: 'إيجار يدوي',
            amount: 3000,
            categoryId: 4, // خدمات
            frequency: RecurrenceFrequency.monthly,
            dayOfMonth: 26,
            autoLog: false,
            nextDueDate: DateTime(2026, 12, 26),
            createdAt: DateTime(2026, 11, 26),
          ),
        ],
      );

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: now,
          recurringRepoOverride: recurringRepo,
        ),
      );
      await tester.pumpAndSettle();

      // Auto-log item was recorded automatically.
      expect(find.text('باقة نت تلقائي'), findsOneWidget);
      // Manual due card appears and confirms one-tap logging.
      expect(find.byKey(const Key('due_recurring_card')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_due_recurring_2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('due_recurring_card')), findsNothing);
      expect(find.text('إيجار يدوي'), findsOneWidget);

      // Open RecurringExpensesScreen and add a new rule.
      await tester.tap(find.byKey(const Key('open_recurring_from_home_button')));
      await tester.pumpAndSettle();
      expect(find.byType(RecurringExpensesScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_recurring_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('recurring_title_field')),
        'اشتراك جيم',
      );
      await tester.enterText(
        find.byKey(const Key('recurring_amount_field')),
        '500',
      );
      await tester.ensureVisible(find.byKey(const Key('save_recurring_button')));
      await tester.tap(find.byKey(const Key('save_recurring_button')));
      await tester.pumpAndSettle();
      expect(find.text('اشتراك جيم'), findsOneWidget);
    },
  );

  testWidgets(
    'multi-currency and gold valuation converts USD using saved global rates',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final balanceRepo = InMemoryBalanceRepository();
      final usd = await balanceRepo.insertAccount(
        const BalanceAccount(
          name: 'حساب دولار',
          kind: BalanceAccountKind.asset,
          iconKey: 'bank',
          colorValue: 0xFF16A34A,
          unitCode: 'USD',
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: DateTime(2026, 12, 26, 12, 0),
          balanceRepoOverride: balanceRepo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرصيد'));
      await tester.pumpAndSettle();

      // Update global USD rate to 52.
      await tester.tap(find.byKey(const Key('open_asset_rates_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('asset_rate_field_USD')), '52');
      await tester.ensureVisible(find.byKey(const Key('save_asset_rates_button')));
      await tester.tap(find.byKey(const Key('save_asset_rates_button')));
      await tester.pumpAndSettle();

      final recordScroll = find.descendant(
        of: find.byKey(const ValueKey<String>('balance_record_view')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(Key('balance_amount_field_${usd.id}')),
        250,
        scrollable: recordScroll.first,
      );
      await tester.ensureVisible(find.byKey(Key('balance_amount_field_${usd.id}')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(Key('balance_amount_field_${usd.id}')),
        '100',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(Key('converted_value_${usd.id}')), findsOneWidget);
      expect(find.textContaining('5,200 ج.م'), findsWidgets);
    },
  );

  testWidgets(
    'receipt scan OCR auto-fills expense and shows receipt badge in list',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeReceipt = FakeReceiptPlatformBridge(
        nextImagePath: '/tmp/non_existent_receipt_preview.jpg',
        nextOcrText: '''
Carrefour
Date: 2026-12-26
Subtotal 150.00
Total 175.50
''',
      );

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: DateTime(2026, 12, 26, 12, 0),
          receiptBridgeOverride: fakeReceipt,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('fab_add_expense')));
      await tester.pumpAndSettle();

      final formScroll = find.descendant(
        of: find.byType(AddEditExpenseScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('scan_receipt_camera_button')),
        250,
        scrollable: formScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('scan_receipt_camera_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scan_receipt_camera_button')));
      await tester.pumpAndSettle();

      expect(fakeReceipt.captureCalls, 1);
      expect(fakeReceipt.recognizeCalls, 1);
      expect(find.byKey(const Key('ocr_amount_chip_0')), findsOneWidget);
      expect(find.text('175.5'), findsOneWidget);
      expect(find.text('Carrefour'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('save_expense_button')),
        250,
        scrollable: formScroll.first,
      );
      await tester.ensureVisible(find.byKey(const Key('save_expense_button')));
      await tester.tap(find.byKey(const Key('save_expense_button')));
      await tester.pumpAndSettle();

      expect(find.text('Carrefour'), findsOneWidget);
      expect(find.text('إيصال'), findsOneWidget);
    },
  );

  testWidgets(
    'home widget quick action launches calculator expense and settings pins widget',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeWidget = FakeHomeWidgetBridge(
        pendingAction: 'add_expense_calc',
      );

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: DateTime(2026, 12, 26, 12, 0),
          homeWidgetBridgeOverride: fakeWidget,
        ),
      );
      await tester.pumpAndSettle();

      // Pending quick action opened AddEditExpenseScreen with calculator visible.
      expect(find.byType(AddEditExpenseScreen), findsOneWidget);
      expect(find.byKey(const Key('calc_key_apply')), findsOneWidget);
      expect(fakeWidget.updateCalls, greaterThan(0));

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      final settingsScroll = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('setting_pin_widget_tile')),
        250,
        scrollable: settingsScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('setting_pin_widget_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('setting_pin_widget_tile')));
      await tester.pumpAndSettle();

      expect(fakeWidget.pinWidgetCalls, 1);
    },
  );

  testWidgets(
    'bank notification capture drains Vodafone Cash/InstaPay, shows Home card, approves/dismisses, and supports manual paste',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeBridge = FakeNotificationCaptureBridge(permissionGranted: true);
      final expenseRepo = InMemoryExpenseRepository();
      final fixedNow = DateTime(2026, 12, 28, 15, 0);

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: fixedNow,
          expenseRepoOverride: expenseRepo,
          notificationCaptureBridgeOverride: fakeBridge,
          initialSettings: const AppSettings(
            autoCheckUpdates: false,
            updateManifestUrl: '',
            bankNotificationCaptureEnabled: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      fakeBridge.emitRaw(
        RawCapturedNotification(
          id: 'r1',
          packageName: 'com.egyptianbanks.instapay',
          appLabel: 'InstaPay',
          title: 'InstaPay',
          body: 'You sent EGP 150.00 to Uber Egypt. Avail bal EGP 3,850.00.',
          timestampMs: fixedNow.millisecondsSinceEpoch,
        ),
      );
      fakeBridge.emitRaw(
        RawCapturedNotification(
          id: 'r2',
          packageName: 'com.vodafone.cash',
          appLabel: 'VF-Cash',
          title: 'VF-Cash',
          body: 'تم تحويل مبلغ 80 جنيه لرقم 01012345678 بنجاح.',
          timestampMs: fixedNow.millisecondsSinceEpoch,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('captured_notifications_card')), findsOneWidget);
      expect(find.textContaining('إشعارات بنكية ومحافظ مقترحة (2)'), findsOneWidget);

      // Approve the first item quickly (Uber Egypt expense = 150).
      await tester.tap(find.byKey(const Key('home_approve_notif_1')));
      await tester.pumpAndSettle();
      // Dismiss the second item.
      await tester.tap(find.byKey(const Key('home_dismiss_notif_2')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('captured_notifications_card')), findsNothing);
      final logged = await expenseRepo.getExpenses();
      expect(logged.length, 1);
      expect(logged.first.amount, 150.0);

      // Open BankNotificationsScreen and test manual paste dialog.
      await tester.tap(find.byKey(const Key('home_quick_bank_notifs')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bank_notif_paste_manual_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('bank_notif_manual_source_field')),
        'CIB',
      );
      await tester.enterText(
        find.byKey(const Key('bank_notif_manual_text_field')),
        'تم خصم 320 جنيه لدى كارفور',
      );
      await tester.tap(find.byKey(const Key('bank_notif_manual_parse_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('كارفور'), findsWidgets);
    },
  );

  testWidgets(
    'debts ledger adds owedToMe and owedByMe debts, logs partial payment with auto-expense, and settles in full',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final expenseRepo = InMemoryExpenseRepository();
      final incomeRepo = InMemoryIncomeRepository();

      await tester.pumpWidget(
        _buildTestApp(
          expenseRepoOverride: expenseRepo,
          incomeRepoOverride: incomeRepo,
        ),
      );
      await tester.pumpAndSettle();

      // Open DebtsScreen via Home quick chip.
      await tester.tap(find.byKey(const Key('home_quick_debts')));
      await tester.pumpAndSettle();

      // Add "ليّا" debt: 1000 from أحمد
      await tester.tap(find.byKey(const Key('fab_add_debt')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('debt_person_field')), 'أحمد');
      await tester.enterText(find.byKey(const Key('debt_amount_field')), '1000');
      await tester.tap(find.byKey(const Key('debt_save_button')));
      await tester.pumpAndSettle();

      // Add "عليّا" debt: 500 to كريم
      await tester.tap(find.byKey(const Key('fab_add_debt')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedButton<DebtDirection>),
          matching: find.text('عليّا للناس'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('debt_person_field')), 'كريم');
      await tester.enterText(find.byKey(const Key('debt_amount_field')), '500');
      await tester.tap(find.byKey(const Key('debt_save_button')));
      await tester.pumpAndSettle();

      // Record partial payment of 200 on debt 2 (عليّا لكريم) -> auto-logs expense!
      await tester.ensureVisible(find.byKey(const Key('debt_add_payment_2')));
      await tester.tap(find.byKey(const Key('debt_add_payment_2')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('debt_payment_amount_field')),
        '200',
      );
      await tester.tap(find.byKey(const Key('debt_payment_confirm_button')));
      await tester.pumpAndSettle();

      final expensesAfterPay = await expenseRepo.getExpenses();
      expect(expensesAfterPay.length, 1);
      expect(expensesAfterPay.first.amount, 200.0);

      // Settle remaining 300 on debt 2 in full.
      await tester.ensureVisible(find.byKey(const Key('debt_settle_full_2')));
      await tester.tap(find.byKey(const Key('debt_settle_full_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('debt_payment_confirm_button')));
      await tester.pumpAndSettle();

      expect((await expenseRepo.getExpenses()).length, 2);
      expect(find.byKey(const Key('debt_card_2')), findsNothing); // moved to settled tab
      await tester.tap(find.byKey(const Key('debts_filter_settled')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('debt_card_2')), findsOneWidget);
    },
  );

  testWidgets(
    'reports screen shows comparison card vs previous month and exports CSV & PDF via bridge',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixedNow = DateTime(2026, 12, 15, 12, 0);
      final fakeExport = FakeExportPlatformBridge();
      final expenseRepo = InMemoryExpenseRepository(
        initialExpenses: <ExpenseModel>[
          ExpenseModel(
            id: 1,
            amount: 1000,
            categoryId: 2,
            title: 'أكل ديسمبر',
            date: DateTime(2026, 12, 10),
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
          ExpenseModel(
            id: 2,
            amount: 800,
            categoryId: 2,
            title: 'أكل نوفمبر',
            date: DateTime(2026, 11, 10),
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
        ],
      );

      await tester.pumpWidget(
        _buildTestApp(
          fixedNow: fixedNow,
          expenseRepoOverride: expenseRepo,
          exportBridgeOverride: fakeExport,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('التقارير'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reports_comparison_card')), findsOneWidget);
      expect(find.text('+25%'), findsWidgets);

      await tester.tap(find.byKey(const Key('reports_export_csv_button')));
      await tester.pumpAndSettle();
      expect(fakeExport.lastSharedFileName, endsWith('.csv'));
      expect(fakeExport.lastSharedContent, startsWith('\uFEFF'));
      expect(fakeExport.lastSharedContent, contains('أكل ديسمبر'));

      await tester.tap(find.byKey(const Key('reports_export_pdf_button')));
      await tester.pumpAndSettle();
      expect(fakeExport.lastPdfHtml, contains('dir="rtl"'));
      expect(fakeExport.lastPdfHtml, contains('أكل ديسمبر'));
    },
  );

  testWidgets(
    'automatic cloud backup uploads silently when enabled and signed in, prunes old auto backups, and preserves manual backups',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cloud = InMemoryCloudBackendService();
      await cloud.signInWithGoogle();
      // Seed 6 old automatic backups + 1 manual backup.
      for (var i = 0; i < 6; i++) {
        await cloud.uploadBackup(
          label: 'نسخة تلقائية · قديمة $i',
          payloadJson: '{"version":5,"i":$i}',
          categoriesCount: 9,
          expensesCount: i,
          incomesCount: 0,
        );
      }
      await cloud.uploadBackup(
        label: 'نسخة يدوية هامة',
        payloadJson: '{"version":5,"manual":true}',
        categoriesCount: 9,
        expensesCount: 1,
        incomesCount: 0,
      );

      final settingsRepo = InMemorySettingsRepository(
        initial: const AppSettings(
          autoCheckUpdates: false,
          updateManifestUrl: '',
          autoCloudBackupEnabled: false,
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          cloudServiceOverride: cloud,
          settingsRepoOverride: settingsRepo,
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings and toggle Automatic Cloud Backup ON.
      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      final settingsScroll = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('setting_auto_cloud_backup_switch')),
        250,
        scrollable: settingsScroll.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('setting_auto_cloud_backup_switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('setting_auto_cloud_backup_switch')));
      await tester.pumpAndSettle();
      // Allow post-frame async upload + prune to complete.
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      final backups = await cloud.listBackups();
      final autoBackups =
          backups.where((b) => b.label.startsWith('نسخة تلقائية')).toList();
      final manualBackups =
          backups.where((b) => b.label == 'نسخة يدوية هامة').toList();

      expect(autoBackups.length, 5);
      expect(manualBackups.length, 1);
      final savedSettings = await settingsRepo.load();
      expect(savedSettings.lastAutoCloudBackupAtMs, isNotNull);
      expect(savedSettings.lastAutoCloudBackupHash, isNotEmpty);
    },
  );

  testWidgets(
    'father assigns allowance and extra balance visible to mother alongside manual balance',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cloud = InMemoryCloudBackendService();
      const fatherUser = CloudUser(
        uid: 'father-uid',
        email: 'father@example.com',
        displayName: 'أحمد',
      );
      const wifeUser = CloudUser(
        uid: 'wife-uid',
        email: 'jasmeen@example.com',
        displayName: 'الأم',
      );

      cloud.setActiveUser(fatherUser);
      final fam = await cloud.createFamily(
        familyName: 'أسرتنا',
        ownerName: 'أحمد',
      );
      cloud.setActiveUser(wifeUser);
      await cloud.joinFamilyByCode(
        code: fam.joinCode,
        memberName: 'الأم',
        role: FamilyRole.wife,
      );
      cloud.setActiveUser(fatherUser);

      final settingsRepo = InMemorySettingsRepository(
        initial: const AppSettings(
          themeMode: ThemeMode.dark,
          currencySymbol: 'ج.م',
          monthStartDay: 1,
          weekStartDay: DateTime.saturday,
          autoCheckUpdates: false,
          updateManifestUrl: '',
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          cloudServiceOverride: cloud,
          settingsRepoOverride: settingsRepo,
        ),
      );
      await tester.pumpAndSettle();

      // Father opens Family tab -> Mother detail screen.
      await tester.tap(find.text('الأسرة'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('member_card_الأم')), findsOneWidget);

      await tester.tap(find.byKey(const Key('member_card_الأم')));
      await tester.pumpAndSettle();

      // Empty state prompt is visible initially.
      expect(find.text('المصروف والرصيد'), findsOneWidget);
      expect(
        find.text('لم يُرسل مصروف أو رصيد إضافي في هذه الفترة بعد.'),
        findsOneWidget,
      );

      // Father sends monthly allowance (2000).
      await tester.tap(find.byKey(const Key('member_detail_add_income_fab')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('assign_member_amount_field')),
        '2000',
      );
      await tester.enterText(
        find.byKey(const Key('assign_member_title_field')),
        'مصروف البيت',
      );
      await tester.tap(find.byKey(const Key('confirm_assign_member_income_button')));
      await tester.pumpAndSettle();

      expect(find.text('مصروف البيت'), findsOneWidget);
      expect(find.textContaining('2,000'), findsWidgets);

      // Father sends extra balance ("رصيد آخر", 500).
      await tester.tap(find.byKey(const Key('member_detail_add_income_fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('assign_member_type_other')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('assign_member_amount_field')),
        '500',
      );
      await tester.enterText(
        find.byKey(const Key('assign_member_title_field')),
        'تحويل إضافي',
      );
      await tester.tap(find.byKey(const Key('confirm_assign_member_income_button')));
      await tester.pumpAndSettle();

      expect(find.text('تحويل إضافي'), findsOneWidget);
      expect(find.textContaining('2,500'), findsWidgets);

      // Now switch to Mother's account (even if settings role is still father,
      // isLinkedMember ensures she still sees what father sent!).
      cloud.setActiveUser(wifeUser);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      // Navigate back to Home tab.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('المصروفات'));
      await tester.pumpAndSettle();

      // Home Hero card shows father-sent balance (2,500).
      expect(find.textContaining('2,500'), findsWidgets);

      // Open IncomeLedgerSheet on Mother's Home screen.
      await tester.tap(find.byKey(const Key('open_income_ledger_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('المرسل من الأب تلقائياً (2)'), findsOneWidget);
      expect(find.text('مصروف البيت'), findsOneWidget);
      expect(find.text('تحويل إضافي'), findsOneWidget);

      // Mother adds manual balance from another source (300).
      await tester.tap(find.byKey(const Key('income_type_other')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('income_amount_field')),
        '300',
      );
      await tester.enterText(
        find.byKey(const Key('income_title_field')),
        'هدية خارجية',
      );
      await tester.tap(find.byKey(const Key('add_income_button')));
      await tester.pumpAndSettle();

      // Combined total is now 2,500 + 300 = 2,800.
      expect(find.text('هدية خارجية'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('income_ledger_total_text'))).data,
        contains('2,800'),
      );
    },
  );
}

class _FakeAppUpdateService extends AppUpdateService {
  _FakeAppUpdateService({required FakeUpdatePlatformBridge bridge})
      : super(bridge: bridge);

  @override
  Future<UpdateCheckResult> checkForUpdate(String rawManifestUrl) async {
    return UpdateCheckResult(
      status: UpdateCheckStatus.updateAvailable,
      installedInfo: await getInstalledInfo(),
      manifest: const UpdateManifest(
        versionCode: 3,
        versionName: '1.2.0',
        arm64ApkUrl: 'https://example.com/masarify-v1.2.0-arm64.apk',
        releaseNotes: 'إضافة ميزة الميزانية الشهرية',
      ),
    );
  }
}
