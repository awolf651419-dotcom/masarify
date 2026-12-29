import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/debt_model.dart';
import 'package:masarify/data/models/expense_filter.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';
import 'package:masarify/data/repositories/balance_repository.dart';
import 'package:masarify/data/repositories/captured_notification_repository.dart';
import 'package:masarify/data/repositories/category_repository.dart';
import 'package:masarify/data/repositories/debt_repository.dart';
import 'package:masarify/data/repositories/expense_repository.dart';
import 'package:masarify/data/repositories/family_member_repository.dart';
import 'package:masarify/data/repositories/income_repository.dart';
import 'package:masarify/data/repositories/recurring_expense_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase appDb;
  late SqliteCategoryRepository categoryRepo;
  late SqliteExpenseRepository expenseRepo;
  late SqliteIncomeRepository incomeRepo;
  late SqliteFamilyMemberRepository familyMemberRepo;
  late SqliteBalanceRepository balanceRepo;

  setUp(() async {
    appDb = AppDatabase(
      factory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
    );
    categoryRepo = SqliteCategoryRepository(appDb);
    expenseRepo = SqliteExpenseRepository(appDb);
    incomeRepo = SqliteIncomeRepository(appDb);
    familyMemberRepo = SqliteFamilyMemberRepository(appDb);
    balanceRepo = SqliteBalanceRepository(appDb);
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

  test('v3 seeds all 11 default daily balance accounts with expected kinds', () async {
    final accounts = await balanceRepo.getAccounts();
    expect(accounts.length, 11);
    expect(accounts.first.name, 'حساب البنك الأهلي');
    expect(
      accounts.any(
        (a) => a.name == 'رصيد النقطة' && a.kind == BalanceAccountKind.signedAsset,
      ),
      isTrue,
    );
    expect(
      accounts.any(
        (a) =>
            a.name.contains('فيزا المشتريات') &&
            a.kind == BalanceAccountKind.creditCard,
      ),
      isTrue,
    );
  });

  test('v3 balance account reorder/add/delete preserves snapshot history and supports upsert + backup', () async {
    final initial = await balanceRepo.getAccounts();
    final ids = initial.map((a) => a.id!).toList();
    final reorderedIds = <int>[ids[1], ids[0], ...ids.sublist(2)];
    await balanceRepo.reorderAccounts(reorderedIds);
    final afterReorder = await balanceRepo.getAccounts();
    expect(afterReorder[0].id, ids[1]);
    expect(afterReorder[1].id, ids[0]);

    // Add a custom gold account
    final gold = await balanceRepo.insertAccount(
      const BalanceAccount(
        name: 'ذهب',
        kind: BalanceAccountKind.asset,
        iconKey: 'savings',
        colorValue: 0xFFCA8A04,
      ),
    );
    expect(gold.id, isNotNull);

    final day = DateTime(2026, 12, 20);
    final bank = afterReorder.firstWhere((a) => a.name == 'حساب البنك الأهلي');
    final point = afterReorder.firstWhere((a) => a.name == 'رصيد النقطة');
    final card = afterReorder.firstWhere((a) => a.isCreditCard);

    await balanceRepo.saveSnapshot(
      DailyBalanceSnapshot(
        dateKey: '2026-12-20',
        date: day,
        note: 'أول تسجيل',
        createdAt: day,
        updatedAt: day,
        entries: <DailyBalanceEntry>[
          DailyBalanceEntry(
            accountId: bank.id!,
            accountNameSnapshot: bank.name,
            kindSnapshot: bank.kind,
            amount: 10000,
          ),
          DailyBalanceEntry(
            accountId: gold.id!,
            accountNameSnapshot: gold.name,
            kindSnapshot: gold.kind,
            amount: 5000,
          ),
          DailyBalanceEntry(
            accountId: point.id!,
            accountNameSnapshot: point.name,
            kindSnapshot: point.kind,
            amount: -300,
          ),
          DailyBalanceEntry(
            accountId: card.id!,
            accountNameSnapshot: card.name,
            kindSnapshot: card.kind,
            amount: 42000,
            creditLimitSnapshot: 50000,
          ),
        ],
      ),
    );

    // Upsert same date_key replaces entries cleanly
    await balanceRepo.saveSnapshot(
      DailyBalanceSnapshot(
        dateKey: '2026-12-20',
        date: day,
        note: 'تحديث',
        createdAt: day,
        updatedAt: day,
        entries: <DailyBalanceEntry>[
          DailyBalanceEntry(
            accountId: bank.id!,
            accountNameSnapshot: bank.name,
            kindSnapshot: bank.kind,
            amount: 12000,
          ),
          DailyBalanceEntry(
            accountId: gold.id!,
            accountNameSnapshot: gold.name,
            kindSnapshot: gold.kind,
            amount: 6000,
          ),
          DailyBalanceEntry(
            accountId: point.id!,
            accountNameSnapshot: point.name,
            kindSnapshot: point.kind,
            amount: -500,
          ),
          DailyBalanceEntry(
            accountId: card.id!,
            accountNameSnapshot: card.name,
            kindSnapshot: card.kind,
            amount: 42000,
            creditLimitSnapshot: 50000,
          ),
        ],
      ),
    );

    final loaded = await balanceRepo.getSnapshotByDateKey('2026-12-20');
    expect(loaded, isNotNull);
    expect(loaded!.note, 'تحديث');
    expect(loaded.totalWithoutCreditCard, 17500);
    expect(loaded.totalCreditCardDebt, 8000);
    expect(loaded.finalNetTotal, 9500);

    // Delete custom gold account — historical snapshot still keeps the entry!
    await balanceRepo.deleteAccount(gold.id!);
    final afterDeleteSnap = await balanceRepo.getSnapshotByDateKey('2026-12-20');
    expect(afterDeleteSnap!.entries.any((e) => e.accountId == gold.id), isTrue);

    final latest = await balanceRepo.getLatestSnapshot(beforeDateKey: '2026-12-25');
    expect(latest?.dateKey, '2026-12-20');

    // Backup & restore round-trip
    final backup = await balanceRepo.getAllForBackup();
    await balanceRepo.deleteSnapshot('2026-12-20');
    expect(await balanceRepo.getSnapshots(), isEmpty);

    await balanceRepo.restoreAll(backup.accounts, backup.snapshots);
    final restoredSnaps = await balanceRepo.getSnapshots();
    expect(restoredSnaps.length, 1);
    expect(restoredSnaps.first.finalNetTotal, 9500);
  });

  test('v4 seeds autoSyncFamilyAllowance on family account and persists all v4 columns across backup', () async {
    final initial = await balanceRepo.getAccounts();
    final familyAcc = initial.firstWhere(
      (a) => a.name == 'المصروف المتبقي للزوجة والأولاد',
    );
    expect(familyAcc.autoSyncFamilyAllowance, isTrue);

    final thndr = initial.firstWhere((a) => a.name == 'استثمار ثندر');
    final card = initial.firstWhere((a) => a.isCreditCard);
    final targetDate = DateTime(2028, 6, 15);

    await balanceRepo.updateAccount(
      thndr.copyWith(
        targetAmount: 100000,
        targetDate: targetDate,
        investedCapital: 25000,
        dueDay: 15,
        monthlyInstallment: 1500,
      ),
    );
    await balanceRepo.updateAccount(
      card.copyWith(
        creditLimit: 50000,
        statementDay: 22,
        dueDay: 10,
      ),
    );

    final refreshed = await balanceRepo.getAccounts();
    final updatedThndr = refreshed.firstWhere((a) => a.id == thndr.id);
    expect(updatedThndr.targetAmount, 100000);
    expect(updatedThndr.targetDate, targetDate);
    expect(updatedThndr.investedCapital, 25000);
    expect(updatedThndr.dueDay, 15);
    expect(updatedThndr.monthlyInstallment, 1500);

    final updatedCard = refreshed.firstWhere((a) => a.id == card.id);
    expect(updatedCard.statementDay, 22);
    expect(updatedCard.dueDay, 10);

    // Backup JSON round-trip preserves all v4 fields.
    final backupJson = updatedThndr.toJson();
    final decoded = BalanceAccount.fromJson(backupJson);
    expect(decoded.targetAmount, 100000);
    expect(decoded.targetDate, targetDate);
    expect(decoded.investedCapital, 25000);
    expect(decoded.dueDay, 15);
    expect(decoded.monthlyInstallment, 1500);

    final backup = await balanceRepo.getAllForBackup();
    await balanceRepo.restoreAll(backup.accounts, backup.snapshots);
    final restoredAccounts = await balanceRepo.getAccounts();
    final restoredThndr = restoredAccounts.firstWhere((a) => a.name == 'استثمار ثندر');
    expect(restoredThndr.investedCapital, 25000);
    expect(restoredThndr.targetAmount, 100000);
  });

  test('v5 persists monthly_budget, receipt_image_path, currency/gold units, and recurring CRUD with category reassignment', () async {
    final recurringRepo = SqliteRecurringExpenseRepository(appDb);

    // 1. Category monthly_budget
    final customCat = await categoryRepo.insert(
      const CategoryModel(
        name: 'اشتراكات',
        iconKey: 'services',
        colorValue: 0xFF7C3AED,
        monthlyBudget: 1500,
      ),
    );
    final fetchedCat =
        (await categoryRepo.getAll()).firstWhere((c) => c.id == customCat.id);
    expect(fetchedCat.monthlyBudget, 1500);

    // 2. Expense receipt_image_path
    final now = DateTime(2026, 12, 26, 16, 0);
    final exp = await expenseRepo.insert(
      ExpenseModel(
        amount: 250,
        categoryId: customCat.id!,
        title: 'فاتورة كهرباء',
        date: now,
        createdAt: now,
        updatedAt: now,
        receiptImagePath: '/data/user/0/com.masarify.app/files/receipts/r1.jpg',
      ),
    );
    final fetchedExp =
        (await expenseRepo.getExpenses()).firstWhere((e) => e.id == exp.id);
    expect(
      fetchedExp.receiptImagePath,
      '/data/user/0/com.masarify.app/files/receipts/r1.jpg',
    );

    // 3. BalanceAccount unit_code / unit_rate & DailyBalanceEntry unit snapshot
    final usdAcc = await balanceRepo.insertAccount(
      const BalanceAccount(
        name: 'دولار',
        kind: BalanceAccountKind.asset,
        iconKey: 'bank',
        colorValue: 0xFF16A34A,
        unitCode: 'USD',
        unitRate: 51.0,
      ),
    );
    final loadedUsd =
        (await balanceRepo.getAccounts()).firstWhere((a) => a.id == usdAcc.id);
    expect(loadedUsd.unitCode, 'USD');
    expect(loadedUsd.unitRate, 51.0);

    await balanceRepo.saveSnapshot(
      DailyBalanceSnapshot(
        dateKey: '2026-12-26',
        date: DateTime(2026, 12, 26),
        createdAt: now,
        updatedAt: now,
        entries: <DailyBalanceEntry>[
          DailyBalanceEntry(
            accountId: usdAcc.id!,
            accountNameSnapshot: usdAcc.name,
            kindSnapshot: usdAcc.kind,
            amount: 10200,
            unitCode: 'USD',
            unitQuantity: 200,
            unitRateSnapshot: 51.0,
          ),
        ],
      ),
    );
    final snap = await balanceRepo.getSnapshotByDateKey('2026-12-26');
    expect(snap!.entries.first.unitCode, 'USD');
    expect(snap.entries.first.unitQuantity, 200);
    expect(snap.entries.first.unitRateSnapshot, 51.0);

    // 4. RecurringExpenseRepository CRUD + category delete reassignment + restoreAll
    final rule = await recurringRepo.insert(
      RecurringExpenseModel(
        title: 'إنترنت منزلي',
        amount: 350,
        categoryId: customCat.id!,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 5,
        autoLog: true,
        nextDueDate: DateTime(2027, 1, 5),
        createdAt: now,
      ),
    );
    expect(rule.id, isNotNull);
    await recurringRepo.update(rule.copyWith(amount: 400));
    expect((await recurringRepo.getAll()).first.amount, 400);

    final cats = await categoryRepo.getAll();
    final other = cats.firstWhere((c) => c.name == 'أخرى');
    await categoryRepo.delete(customCat.id!, reassignToCategoryId: other.id);

    final reassignedRules = await recurringRepo.getAll();
    expect(reassignedRules.length, 1);
    expect(reassignedRules.first.categoryId, other.id);

    await recurringRepo.restoreAll(reassignedRules);
    expect((await recurringRepo.getAll()).first.amount, 400);
    await recurringRepo.delete(reassignedRules.first.id!);
    expect(await recurringRepo.getAll(), isEmpty);
  });

  test('v5->v6 migration creates debts, debt_payments, and captured_notifications tables', () async {
    final v5Path =
        '${await databaseFactoryFfi.getDatabasesPath()}/masarify_v5_upgrade_${DateTime.now().microsecondsSinceEpoch}.db';
    final rawV5 = await databaseFactoryFfi.openDatabase(
      v5Path,
      options: OpenDatabaseOptions(
        version: 5,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE categories (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              icon_key TEXT NOT NULL,
              color_value INTEGER NOT NULL,
              is_default INTEGER NOT NULL DEFAULT 0,
              is_archived INTEGER NOT NULL DEFAULT 0,
              sort_order INTEGER NOT NULL DEFAULT 0,
              monthly_budget REAL NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE expenses (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              amount REAL NOT NULL,
              category_id INTEGER NOT NULL REFERENCES categories(id),
              title TEXT NOT NULL DEFAULT '',
              note TEXT,
              calculation_expression TEXT,
              date INTEGER NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              member_uid TEXT,
              member_name TEXT,
              member_role TEXT,
              family_id TEXT,
              remote_id TEXT,
              receipt_image_path TEXT
            )
          ''');
        },
      ),
    );
    await rawV5.close();

    final upgraded = AppDatabase(factory: databaseFactoryFfi, pathOverride: v5Path);
    addTearDown(() async {
      await upgraded.close();
      await databaseFactoryFfi.deleteDatabase(v5Path);
    });

    final debtRepo = SqliteDebtRepository(upgraded);
    final notifRepo = SqliteCapturedNotificationRepository(upgraded);
    final now = DateTime(2026, 12, 28, 12, 0);

    // 1. Debt CRUD + transactional partial payment + settle + delete payment recompute
    final debt = await debtRepo.insertDebt(
      DebtModel(
        personName: 'أحمد سعيد',
        direction: DebtDirection.owedToMe,
        principalAmount: 1000,
        reason: 'سلفة',
        createdDate: now,
        dueDate: now.add(const Duration(days: 5)),
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(debt.id, isNotNull);

    final p1 = await debtRepo.insertPayment(
      DebtPaymentModel(
        debtId: debt.id!,
        amount: 400,
        date: now,
        note: 'دفعة أولى',
        createdAt: now,
      ),
    );
    var loaded = (await debtRepo.getAllDebts()).first;
    expect(loaded.paidAmount, 400);
    expect(loaded.remainingAmount, 600);
    expect(loaded.isSettled, isFalse);

    final p2 = await debtRepo.insertPayment(
      DebtPaymentModel(
        debtId: debt.id!,
        amount: 600,
        date: now,
        note: 'دفعة أخيرة',
        createdAt: now,
      ),
    );
    loaded = (await debtRepo.getAllDebts()).first;
    expect(loaded.paidAmount, 1000);
    expect(loaded.isSettled, isTrue);

    await debtRepo.deletePayment(p2.id!);
    loaded = (await debtRepo.getAllDebts()).first;
    expect(loaded.paidAmount, 400);
    expect(loaded.isSettled, isFalse);

    // Backup & restore round-trip
    final backup = await debtRepo.getAllForBackup();
    expect(backup.debts.length, 1);
    expect(backup.payments.length, 1);
    await debtRepo.deleteDebt(debt.id!);
    expect(await debtRepo.getAllDebts(), isEmpty);
    expect(await debtRepo.getPaymentsForDebt(debt.id!), isEmpty); // cascade delete
    await debtRepo.restoreAll(backup.debts, backup.payments);
    expect((await debtRepo.getAllDebts()).single.paidAmount, 400);
    expect((await debtRepo.getAllPayments()).single.id, p1.id);

    // 2. Captured notifications dedup & status lifecycle
    final n1 = await notifRepo.insertIfAbsent(
      CapturedNotificationModel(
        fingerprint: 'fp_unique_123',
        sourceLabel: 'فودافون كاش',
        rawBody: 'تم تحويل 200 جنيه',
        kind: CapturedTransactionKind.expense,
        amount: 200,
        suggestedTitle: 'تحويل فودافون كاش',
        receivedAt: now,
        createdAt: now,
      ),
    );
    expect(n1, isNotNull);
    expect(await notifRepo.existsByFingerprint('fp_unique_123'), isTrue);

    final duplicate = await notifRepo.insertIfAbsent(
      CapturedNotificationModel(
        fingerprint: 'fp_unique_123',
        sourceLabel: 'فودافون كاش',
        rawBody: 'تم تحويل 200 جنيه',
        kind: CapturedTransactionKind.expense,
        amount: 200,
        suggestedTitle: 'تحويل فودافون كاش',
        receivedAt: now,
        createdAt: now,
      ),
    );
    expect(duplicate, isNull);

    await notifRepo.updateStatus(
      n1!.id!,
      CapturedNotificationStatus.approved,
      linkedExpenseId: 99,
    );
    final savedNotif = (await notifRepo.getAll()).single;
    expect(savedNotif.status, CapturedNotificationStatus.approved);
    expect(savedNotif.linkedExpenseId, 99);

    await notifRepo.clearProcessedHistory();
    expect(await notifRepo.getAll(), isEmpty);
  });
}

