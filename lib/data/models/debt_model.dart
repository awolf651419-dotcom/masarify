import 'dart:math' as math;

/// Direction of a debt/loan entry in the Debts Ledger (`دفتر الديون والسلف`).
enum DebtDirection {
  owedToMe('owed_to_me', 'ليّا عند الناس', 'ليّا'),
  owedByMe('owed_by_me', 'عليّا للناس', 'عليّا');

  const DebtDirection(this.key, this.labelAr, this.shortLabelAr);

  final String key;
  final String labelAr;
  final String shortLabelAr;

  static DebtDirection fromKey(String? key) {
    return DebtDirection.values.firstWhere(
      (d) => d.key == key,
      orElse: () => DebtDirection.owedToMe,
    );
  }
}

/// A debt or personal loan tracked in SQLite (`debts` table, Schema v6).
class DebtModel {
  const DebtModel({
    this.id,
    required this.personName,
    this.phone,
    required this.direction,
    required this.principalAmount,
    this.paidAmount = 0.0,
    this.reason = '',
    this.note,
    required this.createdDate,
    this.dueDate,
    this.isSettled = false,
    this.settledAt,
    required this.createdAt,
    required this.updatedAt,
    this.payments = const <DebtPaymentModel>[],
  });

  final int? id;
  final String personName;
  final String? phone;
  final DebtDirection direction;
  final double principalAmount;
  final double paidAmount;
  final String reason;
  final String? note;
  final DateTime createdDate;
  final DateTime? dueDate;
  final bool isSettled;
  final DateTime? settledAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<DebtPaymentModel> payments;

  /// Remaining unpaid balance, clamped to `[0, ∞)`.
  double get remainingAmount =>
      isSettled ? 0.0 : math.max(0.0, principalAmount - paidAmount);

  /// Settlement completion ratio in `[0.0, 1.0]`.
  double get progressRatio {
    if (isSettled) return 1.0;
    if (principalAmount <= 0) return 0.0;
    return (paidAmount / principalAmount).clamp(0.0, 1.0);
  }

  /// Calendar days until [dueDate] relative to [now], or `null` if no due date.
  int? daysUntilDue(DateTime now) {
    final due = dueDate;
    if (due == null) return null;
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final dueUtc = DateTime.utc(due.year, due.month, due.day);
    return dueUtc.difference(todayUtc).inDays;
  }

  /// Whether this unsettled debt is past its calendar due date as of [now].
  bool isOverdue(DateTime now) {
    if (isSettled || remainingAmount <= 0.0001) return false;
    final days = daysUntilDue(now);
    return days != null && days < 0;
  }

  DebtModel copyWith({
    int? id,
    String? personName,
    String? phone,
    bool clearPhone = false,
    DebtDirection? direction,
    double? principalAmount,
    double? paidAmount,
    String? reason,
    String? note,
    bool clearNote = false,
    DateTime? createdDate,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? isSettled,
    DateTime? settledAt,
    bool clearSettledAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<DebtPaymentModel>? payments,
  }) {
    return DebtModel(
      id: id ?? this.id,
      personName: personName ?? this.personName,
      phone: clearPhone ? null : (phone ?? this.phone),
      direction: direction ?? this.direction,
      principalAmount: principalAmount ?? this.principalAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      reason: reason ?? this.reason,
      note: clearNote ? null : (note ?? this.note),
      createdDate: createdDate ?? this.createdDate,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      isSettled: isSettled ?? this.isSettled,
      settledAt: clearSettledAt ? null : (settledAt ?? this.settledAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      payments: payments ?? this.payments,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => <String, Object?>{
        if (includeId && id != null) 'id': id,
        'person_name': personName,
        'phone': phone,
        'direction_key': direction.key,
        'principal_amount': principalAmount,
        'paid_amount': paidAmount,
        'reason': reason,
        'note': note,
        'created_date': createdDate.millisecondsSinceEpoch,
        'due_date': dueDate?.millisecondsSinceEpoch,
        'is_settled': isSettled ? 1 : 0,
        'settled_at': settledAt?.millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory DebtModel.fromMap(Map<String, Object?> map) {
    final principalRaw = map['principal_amount'];
    final paidRaw = map['paid_amount'];
    final dueRaw = map['due_date'];
    final settledRaw = map['settled_at'];
    return DebtModel(
      id: map['id'] as int?,
      personName: (map['person_name'] as String?) ?? '',
      phone: map['phone'] as String?,
      direction: DebtDirection.fromKey(map['direction_key'] as String?),
      principalAmount: principalRaw is num ? principalRaw.toDouble() : 0.0,
      paidAmount: paidRaw is num ? paidRaw.toDouble() : 0.0,
      reason: (map['reason'] as String?) ?? '',
      note: map['note'] as String?,
      createdDate: DateTime.fromMillisecondsSinceEpoch(
        (map['created_date'] as int?) ?? 0,
      ),
      dueDate:
          dueRaw is int ? DateTime.fromMillisecondsSinceEpoch(dueRaw) : null,
      isSettled: ((map['is_settled'] as int?) ?? 0) == 1,
      settledAt: settledRaw is int
          ? DateTime.fromMillisecondsSinceEpoch(settledRaw)
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? 0,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'personName': personName,
        'phone': phone,
        'directionKey': direction.key,
        'principalAmount': principalAmount,
        'paidAmount': paidAmount,
        'reason': reason,
        'note': note,
        'createdDate': createdDate.toIso8601String(),
        'dueDate': dueDate?.toIso8601String(),
        'isSettled': isSettled,
        'settledAt': settledAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory DebtModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final principalRaw = json['principalAmount'];
    final paidRaw = json['paidAmount'];
    final dueStr = json['dueDate'] as String?;
    final settledStr = json['settledAt'] as String?;
    return DebtModel(
      id: (json['id'] as num?)?.toInt(),
      personName: (json['personName'] as String?) ?? '',
      phone: json['phone'] as String?,
      direction: DebtDirection.fromKey(json['directionKey'] as String?),
      principalAmount: principalRaw is num ? principalRaw.toDouble() : 0.0,
      paidAmount: paidRaw is num ? paidRaw.toDouble() : 0.0,
      reason: (json['reason'] as String?) ?? '',
      note: json['note'] as String?,
      createdDate:
          DateTime.tryParse((json['createdDate'] as String?) ?? '') ?? now,
      dueDate: dueStr != null ? DateTime.tryParse(dueStr) : null,
      isSettled: json['isSettled'] == true,
      settledAt: settledStr != null ? DateTime.tryParse(settledStr) : null,
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
      updatedAt:
          DateTime.tryParse((json['updatedAt'] as String?) ?? '') ?? now,
    );
  }
}

/// A partial or full repayment recorded against a [DebtModel].
class DebtPaymentModel {
  const DebtPaymentModel({
    this.id,
    required this.debtId,
    required this.amount,
    required this.date,
    this.note,
    this.linkedExpenseId,
    this.linkedIncomeId,
    required this.createdAt,
  });

  final int? id;
  final int debtId;
  final double amount;
  final DateTime date;
  final String? note;
  final int? linkedExpenseId;
  final int? linkedIncomeId;
  final DateTime createdAt;

  DebtPaymentModel copyWith({
    int? id,
    int? debtId,
    double? amount,
    DateTime? date,
    String? note,
    bool clearNote = false,
    int? linkedExpenseId,
    int? linkedIncomeId,
    DateTime? createdAt,
  }) {
    return DebtPaymentModel(
      id: id ?? this.id,
      debtId: debtId ?? this.debtId,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      note: clearNote ? null : (note ?? this.note),
      linkedExpenseId: linkedExpenseId ?? this.linkedExpenseId,
      linkedIncomeId: linkedIncomeId ?? this.linkedIncomeId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => <String, Object?>{
        if (includeId && id != null) 'id': id,
        'debt_id': debtId,
        'amount': amount,
        'date': date.millisecondsSinceEpoch,
        'note': note,
        'linked_expense_id': linkedExpenseId,
        'linked_income_id': linkedIncomeId,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory DebtPaymentModel.fromMap(Map<String, Object?> map) {
    final amountRaw = map['amount'];
    return DebtPaymentModel(
      id: map['id'] as int?,
      debtId: (map['debt_id'] as int?) ?? 0,
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      date: DateTime.fromMillisecondsSinceEpoch((map['date'] as int?) ?? 0),
      note: map['note'] as String?,
      linkedExpenseId: map['linked_expense_id'] as int?,
      linkedIncomeId: map['linked_income_id'] as int?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'debtId': debtId,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
        'linkedExpenseId': linkedExpenseId,
        'linkedIncomeId': linkedIncomeId,
        'createdAt': createdAt.toIso8601String(),
      };

  factory DebtPaymentModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final amountRaw = json['amount'];
    return DebtPaymentModel(
      id: (json['id'] as num?)?.toInt(),
      debtId: (json['debtId'] as num?)?.toInt() ?? 0,
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      date: DateTime.tryParse((json['date'] as String?) ?? '') ?? now,
      note: json['note'] as String?,
      linkedExpenseId: (json['linkedExpenseId'] as num?)?.toInt(),
      linkedIncomeId: (json['linkedIncomeId'] as num?)?.toInt(),
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
    );
  }
}
