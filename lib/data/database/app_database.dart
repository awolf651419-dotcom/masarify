import 'package:masarify/core/constants/balance_presets.dart';
import 'package:masarify/core/constants/category_presets.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Centralized SQLite database manager for Masarify.
///
/// Schema v2 adds `incomes`, `family_members`, and optional family/sync columns
/// on `expenses`. Schema v3 adds `balance_accounts`, `daily_balance_snapshots`,
/// and `daily_balance_entries` with 11 default daily balance accounts.
/// Schema v6 adds `debts`, `debt_payments`, and `captured_notifications`.
class AppDatabase {
  AppDatabase({
    this._factory,
    this._pathOverride,
  });

  static const String databaseName = 'masarify.db';
  static const int schemaVersion = 6;

  static const String categoriesTable = 'categories';
  static const String expensesTable = 'expenses';
  static const String incomesTable = 'incomes';
  static const String familyMembersTable = 'family_members';
  static const String balanceAccountsTable = 'balance_accounts';
  static const String dailyBalanceSnapshotsTable = 'daily_balance_snapshots';
  static const String dailyBalanceEntriesTable = 'daily_balance_entries';
  static const String recurringExpensesTable = 'recurring_expenses';
  static const String debtsTable = 'debts';
  static const String debtPaymentsTable = 'debt_payments';
  static const String capturedNotificationsTable = 'captured_notifications';

  final DatabaseFactory? _factory;
  final String? _pathOverride;
  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;

    final factory = _factory ?? databaseFactory;
    final dbPath = _pathOverride ??
        p.join(await factory.getDatabasesPath(), databaseName);

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _db!;
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $categoriesTable (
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
      CREATE TABLE $expensesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        category_id INTEGER NOT NULL REFERENCES $categoriesTable(id),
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

    await db.execute(
      'CREATE INDEX idx_expenses_date ON $expensesTable(date)',
    );
    await db.execute(
      'CREATE INDEX idx_expenses_category ON $expensesTable(category_id)',
    );

    await _createIncomesAndFamilyTables(db);
    await _createBalanceTables(db);
    await _createRecurringTable(db);
    await _createDebtsTables(db);
    await _createCapturedNotificationsTable(db);

    final batch = db.batch();
    for (var i = 0; i < CategoryPresets.defaultCategories.length; i++) {
      final seed = CategoryPresets.defaultCategories[i];
      batch.insert(categoriesTable, <String, Object?>{
        'name': seed.name,
        'icon_key': seed.iconKey,
        'color_value': seed.colorValue,
        'is_default': 1,
        'is_archived': 0,
        'sort_order': i,
        'monthly_budget': 0.0,
      });
    }
    await batch.commit(noResult: true);

    await _seedDefaultBalanceAccounts(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _addColumnIfMissing(db, expensesTable, 'member_uid', 'TEXT');
      await _addColumnIfMissing(db, expensesTable, 'member_name', 'TEXT');
      await _addColumnIfMissing(db, expensesTable, 'member_role', 'TEXT');
      await _addColumnIfMissing(db, expensesTable, 'family_id', 'TEXT');
      await _addColumnIfMissing(db, expensesTable, 'remote_id', 'TEXT');
      await _createIncomesAndFamilyTables(db);
    }
    if (oldVersion < 3) {
      await _createBalanceTables(db);
      await _seedDefaultBalanceAccounts(db);
    }
    if (oldVersion < 4) {
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'auto_sync_family',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'statement_day',
        'INTEGER',
      );
      await _addColumnIfMissing(db, balanceAccountsTable, 'due_day', 'INTEGER');
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'monthly_installment',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'target_amount',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'target_date',
        'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'invested_capital',
        'REAL NOT NULL DEFAULT 0',
      );
      await db.update(
        balanceAccountsTable,
        <String, Object?>{'auto_sync_family': 1},
        where: 'name = ?',
        whereArgs: <Object>['المصروف المتبقي للزوجة والأولاد'],
      );
    }
    if (oldVersion < 5) {
      await _addColumnIfMissing(
        db,
        categoriesTable,
        'monthly_budget',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        expensesTable,
        'receipt_image_path',
        'TEXT',
      );
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'unit_code',
        "TEXT NOT NULL DEFAULT 'BASE'",
      );
      await _addColumnIfMissing(
        db,
        balanceAccountsTable,
        'unit_rate',
        'REAL NOT NULL DEFAULT 1.0',
      );
      await _addColumnIfMissing(
        db,
        dailyBalanceEntriesTable,
        'unit_code',
        "TEXT NOT NULL DEFAULT 'BASE'",
      );
      await _addColumnIfMissing(
        db,
        dailyBalanceEntriesTable,
        'unit_quantity',
        'REAL',
      );
      await _addColumnIfMissing(
        db,
        dailyBalanceEntriesTable,
        'unit_rate_snapshot',
        'REAL NOT NULL DEFAULT 1.0',
      );
      await _createRecurringTable(db);
    }
    if (oldVersion < 6) {
      await _createDebtsTables(db);
      await _createCapturedNotificationsTable(db);
    }
  }

  Future<void> _createIncomesAndFamilyTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $incomesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        type_key TEXT NOT NULL,
        title TEXT NOT NULL DEFAULT '',
        note TEXT,
        date INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        member_uid TEXT,
        member_name TEXT,
        family_id TEXT,
        remote_id TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_incomes_date ON $incomesTable(date)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $familyMembersTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        remote_uid TEXT,
        name TEXT NOT NULL,
        role_key TEXT NOT NULL,
        monthly_allowance REAL NOT NULL DEFAULT 0,
        is_linked INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _createBalanceTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $balanceAccountsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        kind_key TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        credit_limit REAL NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        is_default INTEGER NOT NULL DEFAULT 0,
        auto_sync_family INTEGER NOT NULL DEFAULT 0,
        statement_day INTEGER,
        due_day INTEGER,
        monthly_installment REAL NOT NULL DEFAULT 0,
        target_amount REAL NOT NULL DEFAULT 0,
        target_date INTEGER,
        invested_capital REAL NOT NULL DEFAULT 0,
        unit_code TEXT NOT NULL DEFAULT 'BASE',
        unit_rate REAL NOT NULL DEFAULT 1.0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $dailyBalanceSnapshotsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date_key TEXT NOT NULL UNIQUE,
        date INTEGER NOT NULL,
        note TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_balance_snapshots_date ON $dailyBalanceSnapshotsTable(date)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $dailyBalanceEntriesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        snapshot_id INTEGER NOT NULL REFERENCES $dailyBalanceSnapshotsTable(id) ON DELETE CASCADE,
        account_id INTEGER NOT NULL,
        account_name_snapshot TEXT NOT NULL,
        kind_snapshot TEXT NOT NULL,
        amount REAL NOT NULL,
        credit_limit_snapshot REAL NOT NULL DEFAULT 0,
        unit_code TEXT NOT NULL DEFAULT 'BASE',
        unit_quantity REAL,
        unit_rate_snapshot REAL NOT NULL DEFAULT 1.0
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_balance_entries_snapshot ON $dailyBalanceEntriesTable(snapshot_id)',
    );
  }

  Future<void> _createRecurringTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $recurringExpensesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        category_id INTEGER NOT NULL REFERENCES $categoriesTable(id) ON DELETE CASCADE,
        frequency_key TEXT NOT NULL,
        day_of_month INTEGER NOT NULL DEFAULT 1,
        note TEXT,
        auto_log INTEGER NOT NULL DEFAULT 1,
        is_active INTEGER NOT NULL DEFAULT 1,
        next_due_date INTEGER NOT NULL,
        last_logged_date INTEGER,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_recurring_next_due ON $recurringExpensesTable(next_due_date)',
    );
  }

  Future<void> _createDebtsTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $debtsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        person_name TEXT NOT NULL,
        phone TEXT,
        direction_key TEXT NOT NULL,
        principal_amount REAL NOT NULL,
        paid_amount REAL NOT NULL DEFAULT 0,
        reason TEXT NOT NULL DEFAULT '',
        note TEXT,
        created_date INTEGER NOT NULL,
        due_date INTEGER,
        is_settled INTEGER NOT NULL DEFAULT 0,
        settled_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_debts_status ON $debtsTable(is_settled, direction_key)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $debtPaymentsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        debt_id INTEGER NOT NULL REFERENCES $debtsTable(id) ON DELETE CASCADE,
        amount REAL NOT NULL,
        date INTEGER NOT NULL,
        note TEXT,
        linked_expense_id INTEGER,
        linked_income_id INTEGER,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_debt_payments_debt ON $debtPaymentsTable(debt_id)',
    );
  }

  Future<void> _createCapturedNotificationsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $capturedNotificationsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        fingerprint TEXT NOT NULL UNIQUE,
        package_name TEXT NOT NULL DEFAULT '',
        source_label TEXT NOT NULL DEFAULT '',
        raw_title TEXT NOT NULL DEFAULT '',
        raw_body TEXT NOT NULL DEFAULT '',
        kind_key TEXT NOT NULL,
        amount REAL NOT NULL,
        remaining_balance REAL,
        merchant_name TEXT NOT NULL DEFAULT '',
        suggested_title TEXT NOT NULL DEFAULT '',
        suggested_category_id INTEGER,
        received_at INTEGER NOT NULL,
        status_key TEXT NOT NULL DEFAULT 'pending',
        linked_expense_id INTEGER,
        linked_income_id INTEGER,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_captured_notifications_status ON $capturedNotificationsTable(status_key, received_at DESC)',
    );
  }

  Future<void> _seedDefaultBalanceAccounts(Database db) async {
    final existing = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM $balanceAccountsTable',
    );
    final count = Sqflite.firstIntValue(existing) ?? 0;
    if (count > 0) return;

    final batch = db.batch();
    for (var i = 0; i < BalancePresets.defaultAccounts.length; i++) {
      final seed = BalancePresets.defaultAccounts[i];
      batch.insert(balanceAccountsTable, <String, Object?>{
        'name': seed.name,
        'kind_key': seed.kind.key,
        'icon_key': seed.iconKey,
        'color_value': seed.colorValue,
        'credit_limit': seed.creditLimit,
        'sort_order': i,
        'is_archived': 0,
        'is_default': 1,
        'auto_sync_family': seed.autoSyncFamilyAllowance ? 1 : 0,
        'statement_day': null,
        'due_day': null,
        'monthly_installment': 0.0,
        'target_amount': 0.0,
        'target_date': null,
        'invested_capital': 0.0,
        'unit_code': 'BASE',
        'unit_rate': 1.0,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String sqlType,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final exists = info.any((row) => row['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $sqlType');
    }
  }

  Future<void> close() async {
    final existing = _db;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
    _db = null;
  }
}
