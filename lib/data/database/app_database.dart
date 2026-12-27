import 'package:masarify/core/constants/category_presets.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Centralized SQLite database manager for Masarify.
///
/// Schema v2 adds `incomes`, `family_members`, and optional family/sync columns
/// on `expenses` while migrating existing v1 databases seamlessly.
class AppDatabase {
  AppDatabase({
    this._factory,
    this._pathOverride,
  });

  static const String databaseName = 'masarify.db';
  static const int schemaVersion = 2;

  static const String categoriesTable = 'categories';
  static const String expensesTable = 'expenses';
  static const String incomesTable = 'incomes';
  static const String familyMembersTable = 'family_members';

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
        sort_order INTEGER NOT NULL DEFAULT 0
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
        remote_id TEXT
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_expenses_date ON $expensesTable(date)',
    );
    await db.execute(
      'CREATE INDEX idx_expenses_category ON $expensesTable(category_id)',
    );

    await _createIncomesAndFamilyTables(db);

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
      });
    }
    await batch.commit(noResult: true);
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
