import 'package:firebase_core/firebase_core.dart';
import 'package:masarify/app.dart';
import 'package:masarify/core/notifications/notification_capture_bridge.dart';
import 'package:masarify/data/cloud/cloud_backend_service.dart';
import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/repositories/balance_repository.dart';
import 'package:masarify/data/repositories/captured_notification_repository.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/debt_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/family_member_repository.dart';
import 'package:masarify/data/repositories/income_repository.dart';
import 'package:masarify/data/repositories/recurring_expense_repository.dart';
import 'package:masarify/data/repositories/settings_repository.dart';
import 'package:masarify/firebase_options.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase initialization skipped: $e');
  }

  final appDatabase = AppDatabase();
  final settingsRepository = SharedPrefsSettingsRepository();
  final categoryRepository = SqliteCategoryRepository(appDatabase);
  final expenseRepository = SqliteExpenseRepository(appDatabase);
  final incomeRepository = SqliteIncomeRepository(appDatabase);
  final familyMemberRepository = SqliteFamilyMemberRepository(appDatabase);
  final balanceRepository = SqliteBalanceRepository(appDatabase);
  final recurringRepository = SqliteRecurringExpenseRepository(appDatabase);
  final debtRepository = SqliteDebtRepository(appDatabase);
  final capturedNotificationRepository =
      SqliteCapturedNotificationRepository(appDatabase);
  final notificationCaptureBridge = MethodChannelNotificationCaptureBridge();
  final cloudService = FirebaseCloudBackendService();

  runApp(
    MasarifyApp(
      settingsRepository: settingsRepository,
      categoryRepository: categoryRepository,
      expenseRepository: expenseRepository,
      incomeRepository: incomeRepository,
      familyMemberRepository: familyMemberRepository,
      balanceRepository: balanceRepository,
      recurringRepository: recurringRepository,
      debtRepository: debtRepository,
      capturedNotificationRepository: capturedNotificationRepository,
      notificationCaptureBridge: notificationCaptureBridge,
      cloudService: cloudService,
    ),
  );
}
