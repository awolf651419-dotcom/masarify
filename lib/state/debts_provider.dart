import 'package:flutter/foundation.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/data/models/debt_model.dart';
import 'package:masarify/data/repositories/debt_repository.dart';

/// Filter tabs inside the Debts Ledger screen.
enum DebtFilterMode {
  all('all', 'الكل'),
  owedToMe('owed_to_me', 'ليّا'),
  owedByMe('owed_by_me', 'عليّا'),
  settled('settled', 'المسدّدة');

  const DebtFilterMode(this.key, this.labelAr);

  final String key;
  final String labelAr;
}

/// Manages debts/loans (`ليّا` / `عليّا`), repayment schedules, and backups.
class DebtsProvider extends ChangeNotifier {
  DebtsProvider(
    this._repository, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DebtRepository _repository;
  final DateTime Function() _clock;

  List<DebtModel> _debts = <DebtModel>[];
  Map<int, List<DebtPaymentModel>> _paymentsByDebtId =
      <int, List<DebtPaymentModel>>{};
  DebtFilterMode _filterMode = DebtFilterMode.all;
  String _searchQuery = '';
  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;
  DebtFilterMode get filterMode => _filterMode;
  String get searchQuery => _searchQuery;
  List<DebtModel> get debts => List.unmodifiable(_debts);

  List<DebtModel> get activeDebts =>
      _debts.where((d) => !d.isSettled).toList(growable: false);

  List<DebtModel> get settledDebts =>
      _debts.where((d) => d.isSettled).toList(growable: false);

  List<DebtModel> get overdueDebts {
    final now = _clock();
    return _debts.where((d) => d.isOverdue(now)).toList(growable: false);
  }

  int get overdueCount => overdueDebts.length;

  double get totalOwedToMe => _debts
      .where((d) => !d.isSettled && d.direction == DebtDirection.owedToMe)
      .fold<double>(0.0, (sum, d) => sum + d.remainingAmount);

  double get totalOwedByMe => _debts
      .where((d) => !d.isSettled && d.direction == DebtDirection.owedByMe)
      .fold<double>(0.0, (sum, d) => sum + d.remainingAmount);

  /// Positive means others owe the user more than the user owes others.
  double get netDebtPosition => totalOwedToMe - totalOwedByMe;

  List<DebtModel> get filteredDebts {
    Iterable<DebtModel> items = _debts;
    switch (_filterMode) {
      case DebtFilterMode.all:
        items = items.where((d) => !d.isSettled);
        break;
      case DebtFilterMode.owedToMe:
        items = items.where(
          (d) => !d.isSettled && d.direction == DebtDirection.owedToMe,
        );
        break;
      case DebtFilterMode.owedByMe:
        items = items.where(
          (d) => !d.isSettled && d.direction == DebtDirection.owedByMe,
        );
        break;
      case DebtFilterMode.settled:
        items = items.where((d) => d.isSettled);
        break;
    }

    final q = ArabicNormalizer.normalize(_searchQuery);
    if (q.isNotEmpty) {
      items = items.where((d) {
        return ArabicNormalizer.matches(d.personName, q) ||
            ArabicNormalizer.matches(d.reason, q) ||
            ArabicNormalizer.matches(d.note ?? '', q) ||
            ArabicNormalizer.matches(d.phone ?? '', q);
      });
    }
    return items.toList(growable: false);
  }

  List<DebtPaymentModel> paymentsForDebt(int debtId) =>
      List.unmodifiable(_paymentsByDebtId[debtId] ?? const <DebtPaymentModel>[]);

  void setFilterMode(DebtFilterMode mode) {
    if (_filterMode == mode) return;
    _filterMode = mode;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  Future<void> load() async {
    final debts = await _repository.getAllDebts();
    final payments = await _repository.getAllPayments();
    final map = <int, List<DebtPaymentModel>>{};
    for (final p in payments) {
      map.putIfAbsent(p.debtId, () => <DebtPaymentModel>[]).add(p);
    }
    _debts = debts;
    _paymentsByDebtId = map;
    _isLoaded = true;
    notifyListeners();
  }

  Future<DebtModel> addDebt({
    required String personName,
    String? phone,
    required DebtDirection direction,
    required double principalAmount,
    String reason = '',
    String? note,
    DateTime? createdDate,
    DateTime? dueDate,
  }) async {
    final now = _clock();
    final cleanPhone = phone?.trim();
    final cleanNote = note?.trim();
    final created = await _repository.insertDebt(
      DebtModel(
        personName: personName.trim(),
        phone: (cleanPhone != null && cleanPhone.isNotEmpty) ? cleanPhone : null,
        direction: direction,
        principalAmount: principalAmount,
        reason: reason.trim(),
        note: (cleanNote != null && cleanNote.isNotEmpty) ? cleanNote : null,
        createdDate: createdDate ?? now,
        dueDate: dueDate,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await load();
    return created;
  }

  Future<void> updateDebt(DebtModel debt) async {
    final settled = debt.principalAmount > 0 &&
        (debt.paidAmount + 0.005) >= debt.principalAmount;
    await _repository.updateDebt(
      debt.copyWith(
        isSettled: settled,
        settledAt: settled ? (debt.settledAt ?? _clock()) : null,
        clearSettledAt: !settled,
        updatedAt: _clock(),
      ),
    );
    await load();
  }

  Future<void> deleteDebt(int id) async {
    await _repository.deleteDebt(id);
    await load();
  }

  Future<DebtPaymentModel> addPayment({
    required int debtId,
    required double amount,
    DateTime? date,
    String? note,
    int? linkedExpenseId,
    int? linkedIncomeId,
  }) async {
    final now = _clock();
    final cleanNote = note?.trim();
    final created = await _repository.insertPayment(
      DebtPaymentModel(
        debtId: debtId,
        amount: amount,
        date: date ?? now,
        note: (cleanNote != null && cleanNote.isNotEmpty) ? cleanNote : null,
        linkedExpenseId: linkedExpenseId,
        linkedIncomeId: linkedIncomeId,
        createdAt: now,
      ),
    );
    await load();
    return created;
  }

  Future<DebtPaymentModel?> settleFull(
    DebtModel debt, {
    String? note,
    int? linkedExpenseId,
    int? linkedIncomeId,
  }) async {
    final id = debt.id;
    if (id == null || debt.remainingAmount <= 0.005) return null;
    return addPayment(
      debtId: id,
      amount: debt.remainingAmount,
      note: note ?? 'سداد كامل',
      linkedExpenseId: linkedExpenseId,
      linkedIncomeId: linkedIncomeId,
    );
  }

  Future<void> deletePayment(int paymentId) async {
    await _repository.deletePayment(paymentId);
    await load();
  }

  Future<({List<DebtModel> debts, List<DebtPaymentModel> payments})>
      getAllForBackup() => _repository.getAllForBackup();

  Future<void> restoreAll(
    List<DebtModel> debts,
    List<DebtPaymentModel> payments,
  ) async {
    await _repository.restoreAll(debts, payments);
    await load();
  }
}
