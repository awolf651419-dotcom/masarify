import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for locally captured bank and wallet notifications.
abstract class CapturedNotificationRepository {
  Future<List<CapturedNotificationModel>> getAll({int limit = 150});
  Future<bool> existsByFingerprint(String fingerprint);
  Future<CapturedNotificationModel?> insertIfAbsent(
    CapturedNotificationModel item,
  );
  Future<void> updateStatus(
    int id,
    CapturedNotificationStatus status, {
    int? linkedExpenseId,
    int? linkedIncomeId,
  });
  Future<void> dismissAllPending();
  Future<void> clearProcessedHistory();
  Future<void> delete(int id);
}

/// SQLite implementation of [CapturedNotificationRepository].
class SqliteCapturedNotificationRepository
    implements CapturedNotificationRepository {
  SqliteCapturedNotificationRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<CapturedNotificationModel>> getAll({int limit = 150}) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.capturedNotificationsTable,
      orderBy:
          "CASE WHEN status_key = 'pending' THEN 0 ELSE 1 END ASC, received_at DESC, id DESC",
      limit: limit,
    );
    return rows.map(CapturedNotificationModel.fromMap).toList();
  }

  @override
  Future<bool> existsByFingerprint(String fingerprint) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.capturedNotificationsTable,
      columns: const <String>['id'],
      where: 'fingerprint = ?',
      whereArgs: <Object>[fingerprint],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<CapturedNotificationModel?> insertIfAbsent(
    CapturedNotificationModel item,
  ) async {
    final db = await _appDatabase.database;
    final id = await db.insert(
      AppDatabase.capturedNotificationsTable,
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (id <= 0) return null;
    return item.copyWith(id: id);
  }

  @override
  Future<void> updateStatus(
    int id,
    CapturedNotificationStatus status, {
    int? linkedExpenseId,
    int? linkedIncomeId,
  }) async {
    final db = await _appDatabase.database;
    final values = <String, Object?>{
      'status_key': status.key,
      'linked_expense_id': ?linkedExpenseId,
      'linked_income_id': ?linkedIncomeId,
    };
    await db.update(
      AppDatabase.capturedNotificationsTable,
      values,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<void> dismissAllPending() async {
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.capturedNotificationsTable,
      <String, Object?>{'status_key': CapturedNotificationStatus.dismissed.key},
      where: 'status_key = ?',
      whereArgs: <Object>[CapturedNotificationStatus.pending.key],
    );
  }

  @override
  Future<void> clearProcessedHistory() async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.capturedNotificationsTable,
      where: 'status_key != ?',
      whereArgs: <Object>[CapturedNotificationStatus.pending.key],
    );
  }

  @override
  Future<void> delete(int id) async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.capturedNotificationsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }
}

/// In-memory implementation of [CapturedNotificationRepository] for tests.
class InMemoryCapturedNotificationRepository
    implements CapturedNotificationRepository {
  InMemoryCapturedNotificationRepository({
    List<CapturedNotificationModel>? initialItems,
  }) {
    if (initialItems != null) {
      _items.addAll(initialItems);
      for (final item in _items) {
        if ((item.id ?? 0) >= _nextId) _nextId = (item.id ?? 0) + 1;
      }
    }
  }

  final List<CapturedNotificationModel> _items = <CapturedNotificationModel>[];
  int _nextId = 1;

  @override
  Future<List<CapturedNotificationModel>> getAll({int limit = 150}) async {
    final sorted = List<CapturedNotificationModel>.from(_items)
      ..sort((a, b) {
        final pendingCmp =
            (a.isPending ? 0 : 1).compareTo(b.isPending ? 0 : 1);
        if (pendingCmp != 0) return pendingCmp;
        final timeCmp = b.receivedAt.compareTo(a.receivedAt);
        if (timeCmp != 0) return timeCmp;
        return (b.id ?? 0).compareTo(a.id ?? 0);
      });
    return sorted.length > limit ? sorted.sublist(0, limit) : sorted;
  }

  @override
  Future<bool> existsByFingerprint(String fingerprint) async {
    return _items.any((i) => i.fingerprint == fingerprint);
  }

  @override
  Future<CapturedNotificationModel?> insertIfAbsent(
    CapturedNotificationModel item,
  ) async {
    if (_items.any((i) => i.fingerprint == item.fingerprint)) return null;
    final created = item.copyWith(id: _nextId++);
    _items.add(created);
    return created;
  }

  @override
  Future<void> updateStatus(
    int id,
    CapturedNotificationStatus status, {
    int? linkedExpenseId,
    int? linkedIncomeId,
  }) async {
    final idx = _items.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    _items[idx] = _items[idx].copyWith(
      status: status,
      linkedExpenseId: linkedExpenseId ?? _items[idx].linkedExpenseId,
      linkedIncomeId: linkedIncomeId ?? _items[idx].linkedIncomeId,
    );
  }

  @override
  Future<void> dismissAllPending() async {
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].isPending) {
        _items[i] = _items[i].copyWith(
          status: CapturedNotificationStatus.dismissed,
        );
      }
    }
  }

  @override
  Future<void> clearProcessedHistory() async {
    _items.removeWhere((i) => !i.isPending);
  }

  @override
  Future<void> delete(int id) async {
    _items.removeWhere((i) => i.id == id);
  }
}
