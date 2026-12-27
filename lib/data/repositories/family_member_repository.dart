import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for local family member tracking records (Wife/Children).
abstract class FamilyMemberRepository {
  Future<List<FamilyMemberLocal>> getAll();
  Future<FamilyMemberLocal> insert(FamilyMemberLocal member);
  Future<void> update(FamilyMemberLocal member);
  Future<void> delete(int id);
}

/// SQLite implementation of [FamilyMemberRepository].
class SqliteFamilyMemberRepository implements FamilyMemberRepository {
  SqliteFamilyMemberRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<FamilyMemberLocal>> getAll() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.familyMembersTable,
      orderBy: 'id ASC',
    );
    return rows.map(FamilyMemberLocal.fromMap).toList();
  }

  @override
  Future<FamilyMemberLocal> insert(FamilyMemberLocal member) async {
    final db = await _appDatabase.database;
    final id = await db.insert(
      AppDatabase.familyMembersTable,
      member.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return member.copyWith(id: id);
  }

  @override
  Future<void> update(FamilyMemberLocal member) async {
    if (member.id == null) return;
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.familyMembersTable,
      member.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[member.id!],
    );
  }

  @override
  Future<void> delete(int id) async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.familyMembersTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }
}

/// In-memory implementation of [FamilyMemberRepository] for tests.
class InMemoryFamilyMemberRepository implements FamilyMemberRepository {
  final List<FamilyMemberLocal> _items = <FamilyMemberLocal>[];
  int _nextId = 1;

  @override
  Future<List<FamilyMemberLocal>> getAll() async =>
      List<FamilyMemberLocal>.from(_items);

  @override
  Future<FamilyMemberLocal> insert(FamilyMemberLocal member) async {
    final created = member.copyWith(id: _nextId++);
    _items.add(created);
    return created;
  }

  @override
  Future<void> update(FamilyMemberLocal member) async {
    final idx = _items.indexWhere((m) => m.id == member.id);
    if (idx != -1) _items[idx] = member;
  }

  @override
  Future<void> delete(int id) async {
    _items.removeWhere((m) => m.id == id);
  }
}
