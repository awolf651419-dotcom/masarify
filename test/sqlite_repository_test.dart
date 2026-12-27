import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/expense_filter.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/family_member_repository.dart';
import 'package:masarify/data/repositories/income_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase appDb;
  late SqliteCategoryRepository categoryRepo;
  late SqliteExpenseRepository expenseRepo;
  late SqliteIncomeRepository incomeRepo;
  late SqliteFamilyMemberRepository familyMemberRepo;

  setUp(() async {
    appDb = AppDatabase(
      factory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
    );
    categoryRepo = SqliteCategoryRepository(appDb);
    expenseRepo = SqliteExpenseRepository(appDb);
    incomeRepo = SqliteIncomeRepository(appDb);
    familyMemberRepo = SqliteFamilyMemberRepository(appDb);
  });

  tearDown(() async {
    await appDb.close();
  });

  test('seeds all 9 default Arabic categories on database creation', () async {
    final cats = await categoryRepo.getAll();
    expect(cats.length, 9);
    expect(
      cats.map((c) => c.name).toList(),
      <String>[
        'مواصلات',
        'أكل',
        'باقة',
        'خدمات',
        'أمي',
        'أخي',
        'مصروف',
        'حصالة',
        'أخرى',
      ],
    );
  });

  test('supports CRUD, calculator expression persistence, search, and filters', () async {
    final cats = await categoryRepo.getAll();
    final food = cats.firstWhere((c) => c.name == 'أكل');
    final mom = cats.firstWhere((c) => c.name == 'أمي');
    final byId = <int, CategoryModel>{
      for (final c in cats) c.id!: c,
    };

    final now = DateTime(2026, 12, 26, 14, 0);
    final e1 = await expenseRepo.insert(
      ExpenseModel(
        amount: 50,
        categoryId: food.id!,
        title: 'غداء وفطار',
        calculationExpression: '25 + 15 + 10',
        date: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final e2 = await expenseRepo.insert(
      ExpenseModel(
        amount: 200,
        categoryId: mom.id!,
        title: 'طلبات البيت',
        date: DateTime(2026, 12, 20, 10, 0),
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(e1.id, isNotNull);
    expect(e2.id, isNotNull);

    // Date range filter
    final recentOnly = await expenseRepo.getExpenses(
      start: DateTime(2026, 12, 25),
      end: DateTime(2027, 1, 25),
      categoriesById: byId,
    );
    expect(recentOnly.length, 1);
    expect(recentOnly.first.calculationExpression, '25 + 15 + 10');

    // Arabic-normalized search across category name ("امي" -> "أمي", "اكل" -> "أكل")
    final momSearch = await expenseRepo.getExpenses(
      filter: const ExpenseFilter(searchQuery: 'امي'),
      categoriesById: byId,
    );
    expect(momSearch.length, 1);
    expect(momSearch.first.title, 'طلبات البيت');

    final foodSearch = await expenseRepo.getExpenses(
      filter: const ExpenseFilter(searchQuery: 'اكل'),
      categoriesById: byId,
    );
    expect(foodSearch.length, 1);
    expect(foodSearch.first.amount, 50);

    // Amount range + sort
    final filtered = await expenseRepo.getExpenses(
      filter: const ExpenseFilter(
        minAmount: 40,
        maxAmount: 250,
        sort: ExpenseSort.highestAmount,
      ),
      categoriesById: byId,
    );
    expect(filtered.map((e) => e.amount).toList(), <double>[200, 50]);

    // Update
    await expenseRepo.update(e1.copyWith(amount: 65, title: 'غداء مع شاي'));
    final updated = await expenseRepo.getExpenses(
      filter: const ExpenseFilter(searchQuery: 'شاي'),
      categoriesById: byId,
    );
    expect(updated.length, 1);
    expect(updated.first.amount, 65);

    // Delete
    await expenseRepo.delete(e2.id!);
    final afterDelete = await expenseRepo.getExpenses(categoriesById: byId);
    expect(afterDelete.length, 1);
  });

  test('custom category add, safe reassignment on delete, and backup/restore', () async {
    final gym = await categoryRepo.insert(
      const CategoryModel(
        name: 'جيم',
        iconKey: 'fitness',
        colorValue: 0xFF0D9488,
      ),
    );
    final cats = await categoryRepo.getAll();
    final other = cats.firstWhere((c) => c.name == 'أخرى');

    final now = DateTime(2026, 12, 26, 12, 0);
    await expenseRepo.insert(
      ExpenseModel(
        amount: 350,
        categoryId: gym.id!,
        title: 'اشتراك شهري',
        date: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    expect(await categoryRepo.countExpenses(gym.id!), 1);

    // Reassign expenses to "أخرى" then delete "جيم".
    await categoryRepo.delete(gym.id!, reassignToCategoryId: other.id);
    expect(await categoryRepo.countExpenses(other.id!), 1);
    final remainingCats = await categoryRepo.getAll();
    expect(remainingCats.any((c) => c.name == 'جيم'), isFalse);

    // Backup & restore round-trip.
    final backup = await expenseRepo.getAllForBackup();
    expect(backup.categories.length, 9);
    expect(backup.expenses.length, 1);

    await expenseRepo.delete(backup.expenses.first.id!);
    expect(await expenseRepo.getExpenses(), isEmpty);

    await expenseRepo.restoreFromBackup(backup.categories, backup.expenses);
    final restored = await expenseRepo.getExpenses();
    expect(restored.length, 1);
    expect(restored.first.amount, 350);
    expect(restored.first.categoryId, other.id);
  });

  test('category reorder persists sort_order in SQLite transaction', () async {
    final initial = await categoryRepo.getAll();
    final ids = initial.map((c) => c.id!).toList();
    // Move the 3rd category to index 0 and swap the first two.
    final reorderedIds = <int>[ids[2], ids[0], ids[1], ...ids.sublist(3)];
    await categoryRepo.reorder(reorderedIds);

    final after = await categoryRepo.getAll();
    expect(after.map((c) => c.id!).toList(), reorderedIds);
    expect(after[0].sortOrder, 0);
    expect(after[1].sortOrder, 1);
    expect(after[2].sortOrder, 2);
  });

  test('v2 incomes CRUD, date filtering, and backup/restore round-trip', () async {
    final now = DateTime(2026, 12, 26, 10, 0);
    final salary = await incomeRepo.insert(
      IncomeModel(
        amount: 9000,
        type: IncomeType.salary,
        title: 'راتب ديسمبر',
        date: now,
        createdAt: now,
        updatedAt: now,
        memberUid: 'father-1',
        memberName: 'الأب',
        familyId: 'fam-1',
        remoteId: 'rem-inc-1',
      ),
    );
    final bonus = await incomeRepo.insert(
      IncomeModel(
        amount: 1500,
        type: IncomeType.bonus,
        title: 'مكافأة',
        date: DateTime(2026, 11, 10, 9, 0),
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(salary.id, isNotNull);
    expect(bonus.id, isNotNull);

    // Date range filter (December only).
    final decOnly = await incomeRepo.getIncomes(
      start: DateTime(2026, 12, 1),
      end: DateTime(2027, 1, 1),
    );
    expect(decOnly.length, 1);
    expect(decOnly.first.type, IncomeType.salary);
    expect(decOnly.first.familyId, 'fam-1');
    expect(decOnly.first.remoteId, 'rem-inc-1');

    // Update
    await incomeRepo.update(salary.copyWith(amount: 9500, title: 'راتب معدل'));
    final updatedAll = await incomeRepo.getIncomes();
    expect(updatedAll.firstWhere((i) => i.id == salary.id).amount, 9500);

    // Backup & restore round-trip
    final snapshot = await incomeRepo.getAllForBackup();
    expect(snapshot.length, 2);

    await incomeRepo.delete(bonus.id!);
    expect((await incomeRepo.getIncomes()).length, 1);

    await incomeRepo.restoreAll(snapshot);
    final restored = await incomeRepo.getIncomes();
    expect(restored.length, 2);
    expect(restored.any((i) => i.type == IncomeType.bonus && i.amount == 1500), isTrue);
  });

  test('v2 family_members CRUD and expense family/sync columns persistence', () async {
    final now = DateTime(2026, 12, 26, 11, 0);
    final wife = await familyMemberRepo.insert(
      FamilyMemberLocal(
        name: 'سارة',
        role: FamilyRole.wife,
        monthlyAllowance: 4000,
        createdAt: now,
      ),
    );
    expect(wife.id, isNotNull);

    final loaded = await familyMemberRepo.getAll();
    expect(loaded.length, 1);
    expect(loaded.first.name, 'سارة');
    expect(loaded.first.role, FamilyRole.wife);
    expect(loaded.first.monthlyAllowance, 4000);
    expect(loaded.first.isLinked, isFalse);

    await familyMemberRepo.update(
      wife.copyWith(
        remoteUid: 'wife-uid-1',
        monthlyAllowance: 4500,
        isLinked: true,
      ),
    );
    final updated = await familyMemberRepo.getAll();
    expect(updated.first.remoteUid, 'wife-uid-1');
    expect(updated.first.monthlyAllowance, 4500);
    expect(updated.first.isLinked, isTrue);

    // Expense with v2 family/sync metadata columns.
    final cats = await categoryRepo.getAll();
    final insertedExpense = await expenseRepo.insert(
      ExpenseModel(
        amount: 120,
        categoryId: cats.first.id!,
        title: 'مشتريات',
        date: now,
        createdAt: now,
        updatedAt: now,
        memberUid: 'wife-uid-1',
        memberName: 'سارة',
        memberRole: 'wife',
        familyId: 'fam-1',
        remoteId: 'fexp-99',
      ),
    );
    final fetched = await expenseRepo.getExpenses();
    final match = fetched.firstWhere((e) => e.id == insertedExpense.id);
    expect(match.memberUid, 'wife-uid-1');
    expect(match.memberName, 'سارة');
    expect(match.memberRole, 'wife');
    expect(match.familyId, 'fam-1');
    expect(match.remoteId, 'fexp-99');

    await familyMemberRepo.delete(wife.id!);
    expect(await familyMemberRepo.getAll(), isEmpty);
  });
}
