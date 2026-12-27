import 'package:masarify/core/constants/balance_presets.dart';
import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/balance_models.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for managing configurable balance accounts and daily
/// net-worth snapshots.
abstract class BalanceRepository {
  Future<List<BalanceAccount>> getAccounts({bool includeArchived = false});
  Future<BalanceAccount> insertAccount(BalanceAccount account);
  Future<void> updateAccount(BalanceAccount account);
  Future<void> reorderAccounts(List<int> orderedIds);
  Future<void> archiveAccount(int id, {required bool archived});
  Future<void> deleteAccount(int id);

  Future<List<DailyBalanceSnapshot>> getSnapshots({DateTime? start, DateTime? end});
  Future<DailyBalanceSnapshot?> getSnapshotByDateKey(String dateKey);
  Future<DailyBalanceSnapshot?> getLatestSnapshot({String? beforeDateKey});
  Future<DailyBalanceSnapshot> saveSnapshot(DailyBalanceSnapshot snapshot);
  Future<void> deleteSnapshot(String dateKey);

  Future<({List<BalanceAccount> accounts, List<DailyBalanceSnapshot> snapshots})>
      getAllForBackup();
  Future<void> restoreAll(
    List<BalanceAccount> accounts,
    List<DailyBalanceSnapshot> snapshots,
  );
}

/// SQLite implementation of [BalanceRepository].
class SqliteBalanceRepository implements BalanceRepository {
  SqliteBalanceRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<BalanceAccount>> getAccounts({bool includeArchived = false}) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.balanceAccountsTable,
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(BalanceAccount.fromMap).toList();
  }

  @override
  Future<BalanceAccount> insertAccount(BalanceAccount account) async {
    final db = await _appDatabase.database;
    final maxRows = await db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS max_order FROM ${AppDatabase.balanceAccountsTable}',
    );
    final nextOrder = account.sortOrder > 0
        ? account.sortOrder
        : ((maxRows.first['max_order'] as int? ?? -1) + 1);
    final toInsert = account.copyWith(sortOrder: nextOrder);
    final id = await db.insert(
      AppDatabase.balanceAccountsTable,
      toInsert.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return toInsert.copyWith(id: id);
  }

  @override
  Future<void> updateAccount(BalanceAccount account) async {
    if (account.id == null) {
      throw ArgumentError('Cannot update a balance account without an id.');
    }
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.balanceAccountsTable,
      account.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[account.id!],
    );
  }

  @override
  Future<void> reorderAccounts(List<int> orderedIds) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update(
          AppDatabase.balanceAccountsTable,
          <String, Object?>{'sort_order': i},
          where: 'id = ?',
          whereArgs: <Object>[orderedIds[i]],
        );
      }
    });
  }

  @override
  Future<void> archiveAccount(int id, {required bool archived}) async {
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.balanceAccountsTable,
      <String, Object?>{'is_archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<void> deleteAccount(int id) async {
    final db = await _appDatabase.database;
    // Past daily_balance_entries intentionally hold snapshot columns without a
    // cascading FK so historical net-worth charts remain accurate.
    await db.delete(
      AppDatabase.balanceAccountsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<List<DailyBalanceSnapshot>> getSnapshots({
    DateTime? start,
    DateTime? end,
  }) async {
    final db = await _appDatabase.database;
    final whereParts = <String>[];
    final args = <Object?>[];

    if (start != null) {
      whereParts.add('date >= ?');
      args.add(start.millisecondsSinceEpoch);
    }
    if (end != null) {
      whereParts.add('date < ?');
      args.add(end.millisecondsSinceEpoch);
    }

    final snapshotRows = await db.query(
      AppDatabase.dailyBalanceSnapshotsTable,
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'date_key ASC',
    );
    if (snapshotRows.isEmpty) return const <DailyBalanceSnapshot>[];

    final entryRows = await db.query(
      AppDatabase.dailyBalanceEntriesTable,
      orderBy: 'id ASC',
    );
    final entriesBySnapshotId = <int, List<DailyBalanceEntry>>{};
    for (final row in entryRows) {
      final entry = DailyBalanceEntry.fromMap(row);
      final snapId = entry.snapshotId;
      if (snapId != null) {
        entriesBySnapshotId
            .putIfAbsent(snapId, () => <DailyBalanceEntry>[])
            .add(entry);
      }
    }

    return snapshotRows
        .map((row) => _snapshotFromRow(row, entriesBySnapshotId))
        .toList();
  }

  @override
  Future<DailyBalanceSnapshot?> getSnapshotByDateKey(String dateKey) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.dailyBalanceSnapshotsTable,
      where: 'date_key = ?',
      whereArgs: <Object>[dateKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final snapRow = rows.first;
    final snapId = snapRow['id'] as int;
    final entryRows = await db.query(
      AppDatabase.dailyBalanceEntriesTable,
      where: 'snapshot_id = ?',
      whereArgs: <Object>[snapId],
      orderBy: 'id ASC',
    );
    return _snapshotFromRow(
      snapRow,
      <int, List<DailyBalanceEntry>>{
        snapId: entryRows.map(DailyBalanceEntry.fromMap).toList(),
      },
    );
  }

  @override
  Future<DailyBalanceSnapshot?> getLatestSnapshot({String? beforeDateKey}) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.dailyBalanceSnapshotsTable,
      where: beforeDateKey != null ? 'date_key < ?' : null,
      whereArgs: beforeDateKey != null ? <Object>[beforeDateKey] : null,
      orderBy: 'date_key DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final snapRow = rows.first;
    final snapId = snapRow['id'] as int;
    final entryRows = await db.query(
      AppDatabase.dailyBalanceEntriesTable,
      where: 'snapshot_id = ?',
      whereArgs: <Object>[snapId],
      orderBy: 'id ASC',
    );
    return _snapshotFromRow(
      snapRow,
      <int, List<DailyBalanceEntry>>{
        snapId: entryRows.map(DailyBalanceEntry.fromMap).toList(),
      },
    );
  }

  @override
  Future<DailyBalanceSnapshot> saveSnapshot(DailyBalanceSnapshot snapshot) async {
    final db = await _appDatabase.database;
    return db.transaction((txn) async {
      final existing = await txn.query(
        AppDatabase.dailyBalanceSnapshotsTable,
        where: 'date_key = ?',
        whereArgs: <Object>[snapshot.dateKey],
        limit: 1,
      );

      final int snapshotId;
      final DateTime createdAt;
      if (existing.isNotEmpty) {
        snapshotId = existing.first['id'] as int;
        createdAt = DateTime.fromMillisecondsSinceEpoch(
          (existing.first['created_at'] as int?) ??
              snapshot.createdAt.millisecondsSinceEpoch,
        );
        await txn.update(
          AppDatabase.dailyBalanceSnapshotsTable,
          <String, Object?>{
            'date': snapshot.date.millisecondsSinceEpoch,
            'note': snapshot.note,
            'updated_at': snapshot.updatedAt.millisecondsSinceEpoch,
          },
          where: 'id = ?',
          whereArgs: <Object>[snapshotId],
        );
        await txn.delete(
          AppDatabase.dailyBalanceEntriesTable,
          where: 'snapshot_id = ?',
          whereArgs: <Object>[snapshotId],
        );
      } else {
        createdAt = snapshot.createdAt;
        snapshotId = await txn.insert(
          AppDatabase.dailyBalanceSnapshotsTable,
          <String, Object?>{
            'date_key': snapshot.dateKey,
            'date': snapshot.date.millisecondsSinceEpoch,
            'note': snapshot.note,
            'created_at': createdAt.millisecondsSinceEpoch,
            'updated_at': snapshot.updatedAt.millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }

      final storedEntries = <DailyBalanceEntry>[];
      for (final entry in snapshot.entries) {
        final entryId = await txn.insert(
          AppDatabase.dailyBalanceEntriesTable,
          entry.toMap(overrideSnapshotId: snapshotId),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
        storedEntries.add(entry.copyWith(id: entryId, snapshotId: snapshotId));
      }

      return snapshot.copyWith(
        id: snapshotId,
        createdAt: createdAt,
        entries: storedEntries,
      );
    });
  }

  @override
  Future<void> deleteSnapshot(String dateKey) async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.dailyBalanceSnapshotsTable,
      where: 'date_key = ?',
      whereArgs: <Object>[dateKey],
    );
  }

  @override
  Future<({List<BalanceAccount> accounts, List<DailyBalanceSnapshot> snapshots})>
      getAllForBackup() async {
    final accounts = await getAccounts(includeArchived: true);
    final snapshots = await getSnapshots();
    return (accounts: accounts, snapshots: snapshots);
  }

  @override
  Future<void> restoreAll(
    List<BalanceAccount> accounts,
    List<DailyBalanceSnapshot> snapshots,
  ) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(AppDatabase.dailyBalanceEntriesTable);
      await txn.delete(AppDatabase.dailyBalanceSnapshotsTable);
      await txn.delete(AppDatabase.balanceAccountsTable);

      for (final account in accounts) {
        await txn.insert(
          AppDatabase.balanceAccountsTable,
          account.toMap(includeId: account.id != null),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final snap in snapshots) {
        final snapId = await txn.insert(
          AppDatabase.dailyBalanceSnapshotsTable,
          <String, Object?>{
            if (snap.id != null) 'id': snap.id,
            'date_key': snap.dateKey,
            'date': snap.date.millisecondsSinceEpoch,
            'note': snap.note,
            'created_at': snap.createdAt.millisecondsSinceEpoch,
            'updated_at': snap.updatedAt.millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        for (final entry in snap.entries) {
          await txn.insert(
            AppDatabase.dailyBalanceEntriesTable,
            entry.toMap(overrideSnapshotId: snapId),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  DailyBalanceSnapshot _snapshotFromRow(
    Map<String, Object?> row,
    Map<int, List<DailyBalanceEntry>> entriesBySnapshotId,
  ) {
    final id = row['id'] as int;
    return DailyBalanceSnapshot(
      id: id,
      dateKey: (row['date_key'] as String?) ?? '',
      date: DateTime.fromMillisecondsSinceEpoch((row['date'] as int?) ?? 0),
      note: row['note'] as String?,
      entries: entriesBySnapshotId[id] ?? const <DailyBalanceEntry>[],
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (row['created_at'] as int?) ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (row['updated_at'] as int?) ?? 0,
      ),
    );
  }
}

/// In-memory implementation of [BalanceRepository] for unit & widget tests.
class InMemoryBalanceRepository implements BalanceRepository {
  InMemoryBalanceRepository({
    List<BalanceAccount>? initialAccounts,
    List<DailyBalanceSnapshot>? initialSnapshots,
  }) {
    final seeds = initialAccounts ??
        <BalanceAccount>[
          for (var i = 0; i < BalancePresets.defaultAccounts.length; i++)
            BalanceAccount(
              id: i + 1,
              name: BalancePresets.defaultAccounts[i].name,
              kind: BalancePresets.defaultAccounts[i].kind,
              iconKey: BalancePresets.defaultAccounts[i].iconKey,
              colorValue: BalancePresets.defaultAccounts[i].colorValue,
              creditLimit: BalancePresets.defaultAccounts[i].creditLimit,
              sortOrder: i,
              isDefault: true,
              autoSyncFamilyAllowance:
                  BalancePresets.defaultAccounts[i].autoSyncFamilyAllowance,
            ),
        ];
    _accounts.addAll(seeds);
    for (final a in _accounts) {
      if ((a.id ?? 0) >= _nextAccountId) _nextAccountId = (a.id ?? 0) + 1;
    }

    if (initialSnapshots != null) {
      for (final s in initialSnapshots) {
        final sid = s.id ?? _nextSnapshotId++;
        if (sid >= _nextSnapshotId) _nextSnapshotId = sid + 1;
        _snapshots[s.dateKey] = s.copyWith(id: sid);
      }
    }
  }

  final List<BalanceAccount> _accounts = <BalanceAccount>[];
  final Map<String, DailyBalanceSnapshot> _snapshots =
      <String, DailyBalanceSnapshot>{};
  int _nextAccountId = 1;
  int _nextSnapshotId = 1;
  int _nextEntryId = 1;

  @override
  Future<List<BalanceAccount>> getAccounts({bool includeArchived = false}) async {
    final list = includeArchived
        ? List<BalanceAccount>.from(_accounts)
        : _accounts.where((a) => !a.isArchived).toList();
    list.sort((a, b) {
      final cmp = a.sortOrder.compareTo(b.sortOrder);
      if (cmp != 0) return cmp;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return list;
  }

  @override
  Future<BalanceAccount> insertAccount(BalanceAccount account) async {
    final maxOrder = _accounts.isEmpty
        ? -1
        : _accounts.map((a) => a.sortOrder).reduce((a, b) => a > b ? a : b);
    final created = account.copyWith(
      id: _nextAccountId++,
      sortOrder: account.sortOrder > 0 ? account.sortOrder : maxOrder + 1,
    );
    _accounts.add(created);
    return created;
  }

  @override
  Future<void> updateAccount(BalanceAccount account) async {
    final idx = _accounts.indexWhere((a) => a.id == account.id);
    if (idx != -1) _accounts[idx] = account;
  }

  @override
  Future<void> reorderAccounts(List<int> orderedIds) async {
    for (var i = 0; i < orderedIds.length; i++) {
      final idx = _accounts.indexWhere((a) => a.id == orderedIds[i]);
      if (idx != -1) _accounts[idx] = _accounts[idx].copyWith(sortOrder: i);
    }
  }

  @override
  Future<void> archiveAccount(int id, {required bool archived}) async {
    final idx = _accounts.indexWhere((a) => a.id == id);
    if (idx != -1) _accounts[idx] = _accounts[idx].copyWith(isArchived: archived);
  }

  @override
  Future<void> deleteAccount(int id) async {
    _accounts.removeWhere((a) => a.id == id);
  }

  @override
  Future<List<DailyBalanceSnapshot>> getSnapshots({
    DateTime? start,
    DateTime? end,
  }) async {
    final list = _snapshots.values.where((s) {
      if (start != null && s.date.isBefore(start)) return false;
      if (end != null && !s.date.isBefore(end)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return list;
  }

  @override
  Future<DailyBalanceSnapshot?> getSnapshotByDateKey(String dateKey) async =>
      _snapshots[dateKey];

  @override
  Future<DailyBalanceSnapshot?> getLatestSnapshot({String? beforeDateKey}) async {
    final candidates = _snapshots.values
        .where(
          (s) => beforeDateKey == null || s.dateKey.compareTo(beforeDateKey) < 0,
        )
        .toList()
      ..sort((a, b) => b.dateKey.compareTo(a.dateKey));
    return candidates.isEmpty ? null : candidates.first;
  }

  @override
  Future<DailyBalanceSnapshot> saveSnapshot(DailyBalanceSnapshot snapshot) async {
    final existing = _snapshots[snapshot.dateKey];
    final snapId = existing?.id ?? _nextSnapshotId++;
    final storedEntries = snapshot.entries
        .map(
          (e) => e.copyWith(
            id: e.id ?? _nextEntryId++,
            snapshotId: snapId,
          ),
        )
        .toList();
    final saved = snapshot.copyWith(
      id: snapId,
      createdAt: existing?.createdAt ?? snapshot.createdAt,
      entries: storedEntries,
    );
    _snapshots[saved.dateKey] = saved;
    return saved;
  }

  @override
  Future<void> deleteSnapshot(String dateKey) async {
    _snapshots.remove(dateKey);
  }

  @override
  Future<({List<BalanceAccount> accounts, List<DailyBalanceSnapshot> snapshots})>
      getAllForBackup() async {
    return (
      accounts: await getAccounts(includeArchived: true),
      snapshots: await getSnapshots(),
    );
  }

  @override
  Future<void> restoreAll(
    List<BalanceAccount> accounts,
    List<DailyBalanceSnapshot> snapshots,
  ) async {
    _accounts
      ..clear()
      ..addAll(accounts);
    _nextAccountId = 1;
    for (final a in _accounts) {
      if ((a.id ?? 0) >= _nextAccountId) _nextAccountId = (a.id ?? 0) + 1;
    }

    _snapshots.clear();
    _nextSnapshotId = 1;
    for (final s in snapshots) {
      final sid = s.id ?? _nextSnapshotId++;
      if (sid >= _nextSnapshotId) _nextSnapshotId = sid + 1;
      _snapshots[s.dateKey] = s.copyWith(id: sid);
    }
  }
}
