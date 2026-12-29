/// Whether a captured bank/wallet notification represents spending or income.
enum CapturedTransactionKind {
  expense('expense', 'مصروف'),
  income('income', 'دخل');

  const CapturedTransactionKind(this.key, this.labelAr);

  final String key;
  final String labelAr;

  static CapturedTransactionKind fromKey(String? key) {
    return CapturedTransactionKind.values.firstWhere(
      (k) => k.key == key,
      orElse: () => CapturedTransactionKind.expense,
    );
  }
}

/// Review state of a captured bank/wallet notification.
enum CapturedNotificationStatus {
  pending('pending', 'بانتظار المراجعة'),
  approved('approved', 'تم التسجيل'),
  dismissed('dismissed', 'تم التجاهل');

  const CapturedNotificationStatus(this.key, this.labelAr);

  final String key;
  final String labelAr;

  static CapturedNotificationStatus fromKey(String? key) {
    return CapturedNotificationStatus.values.firstWhere(
      (s) => s.key == key,
      orElse: () => CapturedNotificationStatus.pending,
    );
  }
}

/// Raw notification payload drained from Android `BankNotificationListenerService`.
class RawCapturedNotification {
  const RawCapturedNotification({
    required this.id,
    required this.packageName,
    required this.appLabel,
    required this.title,
    required this.body,
    required this.timestampMs,
  });

  final String id;
  final String packageName;
  final String appLabel;
  final String title;
  final String body;
  final int timestampMs;

  DateTime get timestamp => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  factory RawCapturedNotification.fromMap(Map<Object?, Object?> map) {
    final tsRaw = map['timestampMs'];
    return RawCapturedNotification(
      id: (map['id'] as String?) ?? '',
      packageName: (map['packageName'] as String?) ?? '',
      appLabel: (map['appLabel'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      timestampMs: tsRaw is num
          ? tsRaw.toInt()
          : DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, Object> toMap() => <String, Object>{
        'id': id,
        'packageName': packageName,
        'appLabel': appLabel,
        'title': title,
        'body': body,
        'timestampMs': timestampMs,
      };
}

/// Parsed bank/wallet notification persisted locally in SQLite Schema v6.
class CapturedNotificationModel {
  const CapturedNotificationModel({
    this.id,
    required this.fingerprint,
    this.packageName = '',
    this.sourceLabel = '',
    this.rawTitle = '',
    this.rawBody = '',
    required this.kind,
    required this.amount,
    this.remainingBalance,
    this.merchantName = '',
    this.suggestedTitle = '',
    this.suggestedCategoryId,
    required this.receivedAt,
    this.status = CapturedNotificationStatus.pending,
    this.linkedExpenseId,
    this.linkedIncomeId,
    required this.createdAt,
  });

  final int? id;
  final String fingerprint;
  final String packageName;
  final String sourceLabel;
  final String rawTitle;
  final String rawBody;
  final CapturedTransactionKind kind;
  final double amount;
  final double? remainingBalance;
  final String merchantName;
  final String suggestedTitle;
  final int? suggestedCategoryId;
  final DateTime receivedAt;
  final CapturedNotificationStatus status;
  final int? linkedExpenseId;
  final int? linkedIncomeId;
  final DateTime createdAt;

  bool get isPending => status == CapturedNotificationStatus.pending;

  CapturedNotificationModel copyWith({
    int? id,
    String? fingerprint,
    String? packageName,
    String? sourceLabel,
    String? rawTitle,
    String? rawBody,
    CapturedTransactionKind? kind,
    double? amount,
    double? remainingBalance,
    bool clearRemainingBalance = false,
    String? merchantName,
    String? suggestedTitle,
    int? suggestedCategoryId,
    bool clearSuggestedCategoryId = false,
    DateTime? receivedAt,
    CapturedNotificationStatus? status,
    int? linkedExpenseId,
    int? linkedIncomeId,
    DateTime? createdAt,
  }) {
    return CapturedNotificationModel(
      id: id ?? this.id,
      fingerprint: fingerprint ?? this.fingerprint,
      packageName: packageName ?? this.packageName,
      sourceLabel: sourceLabel ?? this.sourceLabel,
      rawTitle: rawTitle ?? this.rawTitle,
      rawBody: rawBody ?? this.rawBody,
      kind: kind ?? this.kind,
      amount: amount ?? this.amount,
      remainingBalance: clearRemainingBalance
          ? null
          : (remainingBalance ?? this.remainingBalance),
      merchantName: merchantName ?? this.merchantName,
      suggestedTitle: suggestedTitle ?? this.suggestedTitle,
      suggestedCategoryId: clearSuggestedCategoryId
          ? null
          : (suggestedCategoryId ?? this.suggestedCategoryId),
      receivedAt: receivedAt ?? this.receivedAt,
      status: status ?? this.status,
      linkedExpenseId: linkedExpenseId ?? this.linkedExpenseId,
      linkedIncomeId: linkedIncomeId ?? this.linkedIncomeId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => <String, Object?>{
        if (includeId && id != null) 'id': id,
        'fingerprint': fingerprint,
        'package_name': packageName,
        'source_label': sourceLabel,
        'raw_title': rawTitle,
        'raw_body': rawBody,
        'kind_key': kind.key,
        'amount': amount,
        'remaining_balance': remainingBalance,
        'merchant_name': merchantName,
        'suggested_title': suggestedTitle,
        'suggested_category_id': suggestedCategoryId,
        'received_at': receivedAt.millisecondsSinceEpoch,
        'status_key': status.key,
        'linked_expense_id': linkedExpenseId,
        'linked_income_id': linkedIncomeId,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory CapturedNotificationModel.fromMap(Map<String, Object?> map) {
    final amountRaw = map['amount'];
    final balRaw = map['remaining_balance'];
    return CapturedNotificationModel(
      id: map['id'] as int?,
      fingerprint: (map['fingerprint'] as String?) ?? '',
      packageName: (map['package_name'] as String?) ?? '',
      sourceLabel: (map['source_label'] as String?) ?? '',
      rawTitle: (map['raw_title'] as String?) ?? '',
      rawBody: (map['raw_body'] as String?) ?? '',
      kind: CapturedTransactionKind.fromKey(map['kind_key'] as String?),
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      remainingBalance: balRaw is num ? balRaw.toDouble() : null,
      merchantName: (map['merchant_name'] as String?) ?? '',
      suggestedTitle: (map['suggested_title'] as String?) ?? '',
      suggestedCategoryId: map['suggested_category_id'] as int?,
      receivedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['received_at'] as int?) ?? 0,
      ),
      status: CapturedNotificationStatus.fromKey(map['status_key'] as String?),
      linkedExpenseId: map['linked_expense_id'] as int?,
      linkedIncomeId: map['linked_income_id'] as int?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
    );
  }
}
