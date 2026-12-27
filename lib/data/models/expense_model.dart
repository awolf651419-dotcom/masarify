/// Daily expense transaction persisted in SQLite.
class ExpenseModel {
  const ExpenseModel({
    this.id,
    required this.amount,
    required this.categoryId,
    this.title = '',
    this.note,
    this.calculationExpression,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
    this.memberUid,
    this.memberName,
    this.memberRole,
    this.familyId,
    this.remoteId,
    this.receiptImagePath,
  });

  final int? id;
  final double amount;
  final int categoryId;
  final String title;
  final String? note;

  /// Original arithmetic expression when entered via the built-in calculator
  /// (for example: `25 + 15 + 10`).
  final String? calculationExpression;

  final DateTime date;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Optional family attribution & cloud sync metadata (SQLite v2).
  final String? memberUid;
  final String? memberName;
  final String? memberRole;
  final String? familyId;
  final String? remoteId;

  /// Optional local file path of an attached/scanned receipt image (SQLite v5).
  final String? receiptImagePath;

  ExpenseModel copyWith({
    int? id,
    double? amount,
    int? categoryId,
    String? title,
    String? note,
    bool clearNote = false,
    String? calculationExpression,
    bool clearCalculationExpression = false,
    DateTime? date,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? memberUid,
    String? memberName,
    String? memberRole,
    String? familyId,
    String? remoteId,
    String? receiptImagePath,
    bool clearReceiptImagePath = false,
  }) {
    return ExpenseModel(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      title: title ?? this.title,
      note: clearNote ? null : (note ?? this.note),
      calculationExpression: clearCalculationExpression
          ? null
          : (calculationExpression ?? this.calculationExpression),
      date: date ?? this.date,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      memberUid: memberUid ?? this.memberUid,
      memberName: memberName ?? this.memberName,
      memberRole: memberRole ?? this.memberRole,
      familyId: familyId ?? this.familyId,
      remoteId: remoteId ?? this.remoteId,
      receiptImagePath: clearReceiptImagePath
          ? null
          : (receiptImagePath ?? this.receiptImagePath),
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) {
    return <String, Object?>{
      if (includeId && id != null) 'id': id,
      'amount': amount,
      'category_id': categoryId,
      'title': title,
      'note': note,
      'calculation_expression': calculationExpression,
      'date': date.millisecondsSinceEpoch,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'member_uid': memberUid,
      'member_name': memberName,
      'member_role': memberRole,
      'family_id': familyId,
      'remote_id': remoteId,
      'receipt_image_path': receiptImagePath,
    };
  }

  factory ExpenseModel.fromMap(Map<String, Object?> map) {
    final amountRaw = map['amount'];
    return ExpenseModel(
      id: map['id'] as int?,
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      categoryId: (map['category_id'] as int?) ?? 0,
      title: (map['title'] as String?) ?? '',
      note: map['note'] as String?,
      calculationExpression: map['calculation_expression'] as String?,
      date: DateTime.fromMillisecondsSinceEpoch((map['date'] as int?) ?? 0),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? 0,
      ),
      memberUid: map['member_uid'] as String?,
      memberName: map['member_name'] as String?,
      memberRole: map['member_role'] as String?,
      familyId: map['family_id'] as String?,
      remoteId: map['remote_id'] as String?,
      receiptImagePath: map['receipt_image_path'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'amount': amount,
        'categoryId': categoryId,
        'title': title,
        'note': note,
        'calculationExpression': calculationExpression,
        'date': date.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'memberUid': memberUid,
        'memberName': memberName,
        'memberRole': memberRole,
        'familyId': familyId,
        'remoteId': remoteId,
        'receiptImagePath': receiptImagePath,
      };

  factory ExpenseModel.fromJson(Map<String, dynamic> json) {
    final amountRaw = json['amount'];
    final now = DateTime.now();
    return ExpenseModel(
      id: json['id'] as int?,
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      categoryId: (json['categoryId'] as int?) ?? 0,
      title: (json['title'] as String?) ?? '',
      note: json['note'] as String?,
      calculationExpression: json['calculationExpression'] as String?,
      date: DateTime.tryParse((json['date'] as String?) ?? '') ?? now,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ?? now,
      memberUid: json['memberUid'] as String?,
      memberName: json['memberName'] as String?,
      memberRole: json['memberRole'] as String?,
      familyId: json['familyId'] as String?,
      remoteId: json['remoteId'] as String?,
      receiptImagePath: json['receiptImagePath'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExpenseModel &&
        other.id == id &&
        other.amount == amount &&
        other.categoryId == categoryId &&
        other.title == title &&
        other.note == note &&
        other.calculationExpression == calculationExpression &&
        other.date == date &&
        other.memberUid == memberUid &&
        other.remoteId == remoteId &&
        other.receiptImagePath == receiptImagePath;
  }

  @override
  int get hashCode => Object.hash(
        id,
        amount,
        categoryId,
        title,
        note,
        calculationExpression,
        date,
        memberUid,
        remoteId,
        receiptImagePath,
      );
}
