import 'package:masarify/core/constants/category_presets.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Centralized SQLite database manager for Masarify.
///
/// Future schema changes should increment [schemaVersion] and add migration
/// steps inside [_onUpgrade] so existing user data is preserved safely.
class AppDatabase {
  AppDatabase({
    this._factory,
    this._pathOverride,
  });

  static const String databaseName = 'masarify.db';
  static const int schemaVersion = 1;

  static const String categoriesTable = 'categories';
  static const String expensesTable = 'expenses';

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
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_expenses_date ON $expensesTable(date)',
    );
    await db.execute(
      'CREATE INDEX idx_expenses_category ON $expensesTable(category_id)',
    );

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
    // Migration hook for future schema versions.
    // Example:
    // if (oldVersion < 2) {
    //   await db.execute('ALTER TABLE $expensesTable ADD COLUMN payment_method TEXT');
    // }
  }

  Future<void> close() async {
    final existing = _db;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
    _db = null;
  }
}
