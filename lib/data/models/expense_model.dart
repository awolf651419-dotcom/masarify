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
        other.date == date;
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
      );
}
