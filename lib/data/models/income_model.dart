import 'package:material_ui/material_ui.dart';

/// Categories of income / allowance / extra balance entries.
enum IncomeType {
  salary('salary', 'راتب أساسي', Icons.account_balance_rounded, 0xFF0D9488),
  allowance('allowance', 'مصروف أساسي', Icons.wallet_rounded, 0xFF2563EB),
  bonus('bonus', 'مكافأة', Icons.workspace_premium_rounded, 0xFF16A34A),
  incentive('incentive', 'حافز', Icons.trending_up_rounded, 0xFF7C3AED),
  advance('advance', 'سلفة', Icons.handshake_rounded, 0xFFD97706),
  extra('extra', 'دخل إضافي', Icons.add_card_rounded, 0xFF0891B2),
  other('other', 'رصيد آخر', Icons.payments_rounded, 0xFF64748B);

  const IncomeType(this.key, this.labelAr, this.icon, this.colorValue);

  final String key;
  final String labelAr;
  final IconData icon;
  final int colorValue;

  Color get color => Color(colorValue);

  static IncomeType fromKey(String? key) {
    return IncomeType.values.firstWhere(
      (t) => t.key == key,
      orElse: () => IncomeType.other,
    );
  }
}

/// Income or extra balance item persisted in SQLite (`incomes` table).
class IncomeModel {
  const IncomeModel({
    this.id,
    required this.amount,
    required this.type,
    this.title = '',
    this.note,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
    this.memberUid,
    this.memberName,
    this.familyId,
    this.remoteId,
  });

  final int? id;
  final double amount;
  final IncomeType type;
  final String title;
  final String? note;
  final DateTime date;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? memberUid;
  final String? memberName;
  final String? familyId;
  final String? remoteId;

  String get displayTitle =>
      title.trim().isNotEmpty ? title.trim() : type.labelAr;

  IncomeModel copyWith({
    int? id,
    double? amount,
    IncomeType? type,
    String? title,
    String? note,
    bool clearNote = false,
    DateTime? date,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? memberUid,
    String? memberName,
    String? familyId,
    String? remoteId,
  }) {
    return IncomeModel(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      title: title ?? this.title,
      note: clearNote ? null : (note ?? this.note),
      date: date ?? this.date,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      memberUid: memberUid ?? this.memberUid,
      memberName: memberName ?? this.memberName,
      familyId: familyId ?? this.familyId,
      remoteId: remoteId ?? this.remoteId,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => <String, Object?>{
        if (includeId && id != null) 'id': id,
        'amount': amount,
        'type_key': type.key,
        'title': title,
        'note': note,
        'date': date.millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'member_uid': memberUid,
        'member_name': memberName,
        'family_id': familyId,
        'remote_id': remoteId,
      };

  factory IncomeModel.fromMap(Map<String, Object?> map) {
    final amountRaw = map['amount'];
    return IncomeModel(
      id: map['id'] as int?,
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      type: IncomeType.fromKey(map['type_key'] as String?),
      title: (map['title'] as String?) ?? '',
      note: map['note'] as String?,
      date: DateTime.fromMillisecondsSinceEpoch((map['date'] as int?) ?? 0),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? 0,
      ),
      memberUid: map['member_uid'] as String?,
      memberName: map['member_name'] as String?,
      familyId: map['family_id'] as String?,
      remoteId: map['remote_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'amount': amount,
        'typeKey': type.key,
        'title': title,
        'note': note,
        'date': date.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'memberUid': memberUid,
        'memberName': memberName,
        'familyId': familyId,
        'remoteId': remoteId,
      };

  factory IncomeModel.fromJson(Map<String, dynamic> json) {
    final amountRaw = json['amount'];
    final now = DateTime.now();
    return IncomeModel(
      id: json['id'] as int?,
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      type: IncomeType.fromKey(json['typeKey'] as String?),
      title: (json['title'] as String?) ?? '',
      note: json['note'] as String?,
      date: DateTime.tryParse((json['date'] as String?) ?? '') ?? now,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ?? now,
      memberUid: json['memberUid'] as String?,
      memberName: json['memberName'] as String?,
      familyId: json['familyId'] as String?,
      remoteId: json['remoteId'] as String?,
    );
  }
}
