import 'package:material_ui/material_ui.dart';

/// Role of the user inside the family expense tracking hierarchy.
enum FamilyRole {
  father('father', 'الأب (رئيسي)', 'الأب', Icons.manage_accounts_rounded),
  wife('wife', 'الزوجة', 'الزوجة', Icons.person_3_rounded),
  child('child', 'الأولاد', 'ابن / ابنة', Icons.child_care_rounded);

  const FamilyRole(this.key, this.labelAr, this.shortLabelAr, this.icon);

  final String key;
  final String labelAr;
  final String shortLabelAr;
  final IconData icon;

  bool get isFather => this == FamilyRole.father;

  static FamilyRole fromKey(String? key) {
    return FamilyRole.values.firstWhere(
      (r) => r.key == key,
      orElse: () => FamilyRole.father,
    );
  }
}

/// Shared Firestore family group linked by a shareable [joinCode].
class FamilyGroup {
  const FamilyGroup({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.familyName,
    required this.joinCode,
    required this.memberIds,
    required this.memberNames,
    required this.memberRoles,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final String ownerName;
  final String familyName;
  final String joinCode;
  final List<String> memberIds;
  final Map<String, String> memberNames;
  final Map<String, String> memberRoles;
  final DateTime createdAt;
  final DateTime updatedAt;

  FamilyGroup copyWith({
    String? ownerName,
    String? familyName,
    List<String>? memberIds,
    Map<String, String>? memberNames,
    Map<String, String>? memberRoles,
    DateTime? updatedAt,
  }) {
    return FamilyGroup(
      id: id,
      ownerId: ownerId,
      ownerName: ownerName ?? this.ownerName,
      familyName: familyName ?? this.familyName,
      joinCode: joinCode,
      memberIds: memberIds ?? this.memberIds,
      memberNames: memberNames ?? this.memberNames,
      memberRoles: memberRoles ?? this.memberRoles,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Local SQLite family member record so the Father can also track Wife/Children
/// budgets before they link their phones.
class FamilyMemberLocal {
  const FamilyMemberLocal({
    this.id,
    this.remoteUid,
    required this.name,
    required this.role,
    this.monthlyAllowance = 0.0,
    this.isLinked = false,
    required this.createdAt,
  });

  final int? id;
  final String? remoteUid;
  final String name;
  final FamilyRole role;
  final double monthlyAllowance;
  final bool isLinked;
  final DateTime createdAt;

  String get effectiveKey =>
      (remoteUid != null && remoteUid!.isNotEmpty) ? remoteUid! : 'local_${id ?? name}';

  FamilyMemberLocal copyWith({
    int? id,
    String? remoteUid,
    String? name,
    FamilyRole? role,
    double? monthlyAllowance,
    bool? isLinked,
    DateTime? createdAt,
  }) {
    return FamilyMemberLocal(
      id: id ?? this.id,
      remoteUid: remoteUid ?? this.remoteUid,
      name: name ?? this.name,
      role: role ?? this.role,
      monthlyAllowance: monthlyAllowance ?? this.monthlyAllowance,
      isLinked: isLinked ?? this.isLinked,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => <String, Object?>{
        if (includeId && id != null) 'id': id,
        'remote_uid': remoteUid,
        'name': name,
        'role_key': role.key,
        'monthly_allowance': monthlyAllowance,
        'is_linked': isLinked ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory FamilyMemberLocal.fromMap(Map<String, Object?> map) {
    final allowRaw = map['monthly_allowance'];
    return FamilyMemberLocal(
      id: map['id'] as int?,
      remoteUid: map['remote_uid'] as String?,
      name: (map['name'] as String?) ?? '',
      role: FamilyRole.fromKey(map['role_key'] as String?),
      monthlyAllowance: allowRaw is num ? allowRaw.toDouble() : 0.0,
      isLinked: ((map['is_linked'] as int?) ?? 0) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
    );
  }
}

/// Real-time Firestore expense entry shared inside a family group.
class FamilyExpenseEntry {
  const FamilyExpenseEntry({
    required this.id,
    required this.familyId,
    required this.memberUid,
    required this.memberName,
    required this.memberRole,
    required this.amount,
    required this.categoryName,
    required this.categoryIconKey,
    required this.categoryColorValue,
    this.title = '',
    this.note,
    this.calculationExpression,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String familyId;
  final String memberUid;
  final String memberName;
  final String memberRole;
  final double amount;
  final String categoryName;
  final String categoryIconKey;
  final int categoryColorValue;
  final String title;
  final String? note;
  final String? calculationExpression;
  final DateTime date;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Real-time Firestore allowance/salary/bonus/incentive/advance entry assigned
/// to a family member (typically by the Father).
class FamilyIncomeEntry {
  const FamilyIncomeEntry({
    required this.id,
    required this.familyId,
    required this.targetMemberUid,
    required this.targetMemberName,
    required this.createdByUid,
    required this.typeKey,
    required this.amount,
    this.title = '',
    this.note,
    required this.date,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String familyId;
  final String targetMemberUid;
  final String targetMemberName;
  final String createdByUid;
  final String typeKey;
  final double amount;
  final String title;
  final String? note;
  final DateTime date;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Cloud backup snapshot stored privately in Firestore under `/user_backups/{uid}`.
class CloudBackupSnapshot {
  const CloudBackupSnapshot({
    required this.id,
    required this.uid,
    required this.label,
    required this.version,
    required this.categoriesCount,
    required this.expensesCount,
    required this.incomesCount,
    required this.payloadJson,
    required this.createdAt,
  });

  final String id;
  final String uid;
  final String label;
  final int version;
  final int categoriesCount;
  final int expensesCount;
  final int incomesCount;
  final String payloadJson;
  final DateTime createdAt;
}
