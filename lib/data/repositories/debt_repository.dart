import 'package:masarify/data/database/app_database.dart';
import 'package:masarify/data/models/debt_model.dart';
import 'package:sqflite/sqflite.dart';

/// Repository contract for managing debts/loans and their repayment schedules.
abstract class DebtRepository {
  Future<List<DebtModel>> getAllDebts();
  Future<List<DebtPaymentModel>> getPaymentsForDebt(int debtId);
  Future<List<DebtPaymentModel>> getAllPayments();
  Future<DebtModel> insertDebt(DebtModel debt);
  Future<void> updateDebt(DebtModel debt);
  Future<void> deleteDebt(int id);
  Future<DebtPaymentModel> insertPayment(DebtPaymentModel payment);
  Future<void> deletePayment(int paymentId);
  Future<({List<DebtModel> debts, List<DebtPaymentModel> payments})>
      getAllForBackup();
  Future<void> restoreAll(
    List<DebtModel> debts,
    List<DebtPaymentModel> payments,
  );
}

/// SQLite implementation of [DebtRepository] using transactions for payment sync.
class SqliteDebtRepository implements DebtRepository {
  SqliteDebtRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  static const double _settleEpsilon = 0.005;

  @override
  Future<List<DebtModel>> getAllDebts() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.debtsTable,
      orderBy: 'is_settled ASC, CASE WHEN due_date IS NULL THEN 1 ELSE 0 END ASC, due_date ASC, updated_at DESC',
    );
    return rows.map(DebtModel.fromMap).toList();
  }

  @override
  Future<List<DebtPaymentModel>> getPaymentsForDebt(int debtId) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.debtPaymentsTable,
      where: 'debt_id = ?',
      whereArgs: <Object>[debtId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(DebtPaymentModel.fromMap).toList();
  }

  @override
  Future<List<DebtPaymentModel>> getAllPayments() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      AppDatabase.debtPaymentsTable,
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(DebtPaymentModel.fromMap).toList();
  }

  @override
  Future<DebtModel> insertDebt(DebtModel debt) async {
    final db = await _appDatabase.database;
    final id = await db.insert(
      AppDatabase.debtsTable,
      debt.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return debt.copyWith(id: id);
  }

  @override
  Future<void> updateDebt(DebtModel debt) async {
    if (debt.id == null) {
      throw ArgumentError('Cannot update a debt without an id.');
    }
    final db = await _appDatabase.database;
    await db.update(
      AppDatabase.debtsTable,
      debt.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[debt.id!],
    );
  }

  @override
  Future<void> deleteDebt(int id) async {
    final db = await _appDatabase.database;
    await db.delete(
      AppDatabase.debtsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  @override
  Future<DebtPaymentModel> insertPayment(DebtPaymentModel payment) async {
    final db = await _appDatabase.database;
    return db.transaction((txn) async {
      final paymentId = await txn.insert(
        AppDatabase.debtPaymentsTable,
        payment.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      await _recomputeDebtState(txn, payment.debtId, now: payment.createdAt);
      return payment.copyWith(id: paymentId);
    });
  }

  @override
  Future<void> deletePayment(int paymentId) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      final existing = await txn.query(
        AppDatabase.debtPaymentsTable,
        columns: const <String>['debt_id'],
        where: 'id = ?',
        whereArgs: <Object>[paymentId],
        limit: 1,
      );
      if (existing.isEmpty) return;
      final debtId = existing.first['debt_id'] as int;
      await txn.delete(
        AppDatabase.debtPaymentsTable,
        where: 'id = ?',
        whereArgs: <Object>[paymentId],
      );
      await _recomputeDebtState(txn, debtId, now: DateTime.now());
    });
  }

  Future<void> _recomputeDebtState(
    DatabaseExecutor txn,
    int debtId, {
    required DateTime now,
  }) async {
    final debtRows = await txn.query(
      AppDatabase.debtsTable,
      columns: const <String>['principal_amount', 'settled_at'],
      where: 'id = ?',
      whereArgs: <Object>[debtId],
      limit: 1,
    );
    if (debtRows.isEmpty) return;
    final principalRaw = debtRows.first['principal_amount'];
    final principal = principalRaw is num ? principalRaw.toDouble() : 0.0;
    final existingSettledAt = debtRows.first['settled_at'] as int?;

    final sumRows = await txn.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS total_paid FROM ${AppDatabase.debtPaymentsTable} WHERE debt_id = ?',
      <Object>[debtId],
    );
    final totalPaidRaw = sumRows.first['total_paid'];
    final totalPaid = totalPaidRaw is num ? totalPaidRaw.toDouble() : 0.0;
    final settled = principal > 0 && (totalPaid + _settleEpsilon) >= principal;

    await txn.update(
      AppDatabase.debtsTable,
      <String, Object?>{
        'paid_amount': totalPaid,
        'is_settled': settled ? 1 : 0,
        'settled_at': settled
            ? (existingSettledAt ?? now.millisecondsSinceEpoch)
            : null,
        'updated_at': now.millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object>[debtId],
    );
  }

  @override
  Future<({List<DebtModel> debts, List<DebtPaymentModel> payments})>
      getAllForBackup() async {
    final debts = await getAllDebts();
    final payments = await getAllPayments();
    return (debts: debts, payments: payments);
  }

  @override
  Future<void> restoreAll(
    List<DebtModel> debts,
    List<DebtPaymentModel> payments,
  ) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(AppDatabase.debtPaymentsTable);
      await txn.delete(AppDatabase.debtsTable);

      final validDebtIds = <int>{};
      for (final debt in debts) {
        final insertedId = await txn.insert(
          AppDatabase.debtsTable,
          debt.toMap(includeId: debt.id != null),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        validDebtIds.add(debt.id ?? insertedId);
      }

      for (final payment in payments) {
        if (!validDebtIds.contains(payment.debtId)) continue;
        await txn.insert(
          AppDatabase.debtPaymentsTable,
          payment.toMap(includeId: payment.id != null),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}

/// In-memory implementation of [DebtRepository] for tests.
class InMemoryDebtRepository implements DebtRepository {
  InMemoryDebtRepository({
    List<DebtModel>? initialDebts,
    List<DebtPaymentModel>? initialPayments,
  }) {
    if (initialDebts != null) {
      _debts.addAll(initialDebts);
      for (final d in _debts) {
        if ((d.id ?? 0) >= _nextDebtId) _nextDebtId = (d.id ?? 0) + 1;
      }
    }
    if (initialPayments != null) {
      _payments.addAll(initialPayments);
      for (final p in _payments) {
        if ((p.id ?? 0) >= _nextPaymentId) _nextPaymentId = (p.id ?? 0) + 1;
      }
    }
  }

  static const double _settleEpsilon = 0.005;

  final List<DebtModel> _debts = <DebtModel>[];
  final List<DebtPaymentModel> _payments = <DebtPaymentModel>[];
  int _nextDebtId = 1;
  int _nextPaymentId = 1;

  @override
  Future<List<DebtModel>> getAllDebts() async {
    final sorted = List<DebtModel>.from(_debts)
      ..sort((a, b) {
        final settledCmp = (a.isSettled ? 1 : 0).compareTo(b.isSettled ? 1 : 0);
        if (settledCmp != 0) return settledCmp;
        if (a.dueDate != null && b.dueDate == null) return -1;
        if (a.dueDate == null && b.dueDate != null) return 1;
        if (a.dueDate != null && b.dueDate != null) {
          final dueCmp = a.dueDate!.compareTo(b.dueDate!);
          if (dueCmp != 0) return dueCmp;
        }
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return sorted;
  }

  @override
  Future<List<DebtPaymentModel>> getPaymentsForDebt(int debtId) async {
    final rows = _payments.where((p) => p.debtId == debtId).toList()
      ..sort((a, b) {
        final cmp = b.date.compareTo(a.date);
        return cmp != 0 ? cmp : (b.id ?? 0).compareTo(a.id ?? 0);
      });
    return rows;
  }

  @override
  Future<List<DebtPaymentModel>> getAllPayments() async {
    final rows = List<DebtPaymentModel>.from(_payments)
      ..sort((a, b) {
        final cmp = b.date.compareTo(a.date);
        return cmp != 0 ? cmp : (b.id ?? 0).compareTo(a.id ?? 0);
      });
    return rows;
  }

  @override
  Future<DebtModel> insertDebt(DebtModel debt) async {
    final created = debt.copyWith(id: _nextDebtId++);
    _debts.add(created);
    return created;
  }

  @override
  Future<void> updateDebt(DebtModel debt) async {
    final idx = _debts.indexWhere((d) => d.id == debt.id);
    if (idx != -1) _debts[idx] = debt;
  }

  @override
  Future<void> deleteDebt(int id) async {
    _debts.removeWhere((d) => d.id == id);
    _payments.removeWhere((p) => p.debtId == id);
  }

  @override
  Future<DebtPaymentModel> insertPayment(DebtPaymentModel payment) async {
    final created = payment.copyWith(id: _nextPaymentId++);
    _payments.add(created);
    _recompute(payment.debtId, now: payment.createdAt);
    return created;
  }

  @override
  Future<void> deletePayment(int paymentId) async {
    final idx = _payments.indexWhere((p) => p.id == paymentId);
    if (idx == -1) return;
    final debtId = _payments[idx].debtId;
    _payments.removeAt(idx);
    _recompute(debtId, now: DateTime.now());
  }

  void _recompute(int debtId, {required DateTime now}) {
    final idx = _debts.indexWhere((d) => d.id == debtId);
    if (idx == -1) return;
    final debt = _debts[idx];
    final totalPaid = _payments
        .where((p) => p.debtId == debtId)
        .fold<double>(0.0, (sum, p) => sum + p.amount);
    final settled =
        debt.principalAmount > 0 && (totalPaid + _settleEpsilon) >= debt.principalAmount;
    _debts[idx] = debt.copyWith(
      paidAmount: totalPaid,
      isSettled: settled,
      settledAt: settled ? (debt.settledAt ?? now) : null,
      clearSettledAt: !settled,
      updatedAt: now,
    );
  }

  @override
  Future<({List<DebtModel> debts, List<DebtPaymentModel> payments})>
      getAllForBackup() async {
    return (
      debts: await getAllDebts(),
      payments: await getAllPayments(),
    );
  }

  @override
  Future<void> restoreAll(
    List<DebtModel> debts,
    List<DebtPaymentModel> payments,
  ) async {
    _debts
      ..clear()
      ..addAll(debts);
    final validIds = _debts.map((d) => d.id).whereType<int>().toSet();
    _payments
      ..clear()
      ..addAll(payments.where((p) => validIds.contains(p.debtId)));

    _nextDebtId = 1;
    for (final d in _debts) {
      if ((d.id ?? 0) >= _nextDebtId) _nextDebtId = (d.id ?? 0) + 1;
    }
    _nextPaymentId = 1;
    for (final p in _payments) {
      if ((p.id ?? 0) >= _nextPaymentId) _nextPaymentId = (p.id ?? 0) + 1;
    }
  }
}
