import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/app.dart';
import 'package:masarify/core/update/app_update_service.dart';
import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/core/update/update_platform_bridge.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/settings_repository.dart';
import 'package:masarify/presentation/screens/settings_screen.dart';

Widget _buildTestApp({DateTime? fixedNow}) {
  final settingsRepo = InMemorySettingsRepository(
    initial: const AppSettings(
      autoCheckUpdates: false,
      updateManifestUrl: '',
    ),
  );
  final expenseRepo = InMemoryExpenseRepository();
  final categoryRepo = InMemoryCategoryRepository(
    expenseCounter: expenseRepo.countForCategory,
    onReassignExpenses: expenseRepo.reassignCategory,
  );
  expenseRepo.categoriesProvider = () => <dynamic>[].cast();
  expenseRepo.onRestoreCategories = categoryRepo.replaceAll;

  return MasarifyApp(
    settingsRepository: settingsRepo,
    categoryRepository: categoryRepo,
    expenseRepository: expenseRepo,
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

      // 5. Add a custom category from Categories tab
      await tester.tap(find.text('الأقسام'));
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
    'settings OTA updater flow saves URL, checks update, and displays UpdateDialog',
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

      final settingsRepo = InMemorySettingsRepository(
        initial: const AppSettings(
          autoCheckUpdates: false,
          updateManifestUrl: '',
        ),
      );
      final expenseRepo = InMemoryExpenseRepository();
      final categoryRepo = InMemoryCategoryRepository(
        expenseCounter: expenseRepo.countForCategory,
        onReassignExpenses: expenseRepo.reassignCategory,
      );

      await tester.pumpWidget(
        MasarifyApp(
          settingsRepository: settingsRepo,
          categoryRepository: categoryRepo,
          expenseRepository: expenseRepo,
          updateService: fakeService,
          clock: () => DateTime(2026, 12, 26, 15, 0),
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
        find.byKey(const Key('setting_update_url_tile')),
        250,
        scrollable: settingsScrollable.first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('setting_update_url_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('setting_update_url_tile')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('update_url_field')),
        'https://example.com/version.json',
      );
      await tester.tap(find.byKey(const Key('save_update_url_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('setting_check_updates_tile')),
      );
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
