import 'package:material_ui/material_ui.dart';
import 'package:masarify/app.dart';
import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/settings_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final appDatabase = AppDatabase();
  final settingsRepository = SharedPrefsSettingsRepository();
  final categoryRepository = SqliteCategoryRepository(appDatabase);
  final expenseRepository = SqliteExpenseRepository(appDatabase);

  runApp(
    MasarifyApp(
      settingsRepository: settingsRepository,
      categoryRepository: categoryRepository,
      expenseRepository: expenseRepository,
    ),
  );
}
