import 'dart:math' as math;

import 'package:masarify/core/constants/asset_units.dart';
import 'package:masarify/core/constants/category_presets.dart';
import 'package:material_ui/material_ui.dart';

/// Accounting behavior for a daily balance account/section.
enum BalanceAccountKind {
  asset('asset', 'رصيد عادي'),
  signedAsset('signed_asset', 'موجب أو سالب'),
  creditCard('credit_card', 'فيزا مشتريات');

  const BalanceAccountKind(this.key, this.labelAr);

  final String key;
  final String labelAr;

  static BalanceAccountKind fromKey(String? key) {
    return BalanceAccountKind.values.firstWhere(
      (k) => k.key == key,
      orElse: () => BalanceAccountKind.asset,
    );
  }
}

/// Configurable account/section shown on the Daily Balance screen.
class BalanceAccount {
  const BalanceAccount({
    this.id,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    this.creditLimit = 0.0,
    this.sortOrder = 0,
    this.isArchived = false,
    this.isDefault = false,
    this.autoSyncFamilyAllowance = false,
    this.statementDay,
    this.dueDay,
    this.monthlyInstallment = 0.0,
    this.targetAmount = 0.0,
    this.targetDate,
    this.investedCapital = 0.0,
    this.unitCode = AssetUnits.baseCode,
    this.unitRate = 1.0,
  });

  final int? id;
  final String name;
  final BalanceAccountKind kind;
  final String iconKey;
  final int colorValue;
  final double creditLimit;
  final int sortOrder;
  final bool isArchived;
  final bool isDefault;

  /// Suggestion 2: auto-pull remaining allowance from Family screen.
  final bool autoSyncFamilyAllowance;

  /// Suggestion 3: monthly credit-card statement closing day (1..31).
  final int? statementDay;

  /// Suggestion 3: monthly payment due day (1..31) for cards / gam'iya / installments.
  final int? dueDay;

  /// Suggestion 3: expected monthly installment for non-credit-card accounts.
  final double monthlyInstallment;

  /// Suggestion 4: savings goal target amount (e.g. apartment / piggy bank).
  final double targetAmount;

  /// Suggestion 4: optional target deadline date.
  final DateTime? targetDate;

  /// Suggestion 4: invested capital/principal for ROI tracking (e.g. Thndr).
  final double investedCapital;

  /// SQLite v5: asset currency/gold unit (`BASE`, `USD`, `EUR`, `SAR`, `AED`, `GOLD_21`, `GOLD_24`, `GOLD_18`).
  final String unitCode;

  /// SQLite v5: optional account-level fallback unit-to-base conversion rate.
  final double unitRate;

  IconData get icon => CategoryPresets.iconForKey(iconKey);
  Color get color => Color(colorValue);
  bool get isCreditCard => kind == BalanceAccountKind.creditCard;
  bool get allowsNegative => kind == BalanceAccountKind.signedAsset;
  bool get isForeignOrGold => !isCreditCard && AssetUnits.isForeignOrGold(unitCode);

  BalanceAccount copyWith({
    int? id,
    String? name,
    BalanceAccountKind? kind,
    String? iconKey,
    int? colorValue,
    double? creditLimit,
    int? sortOrder,
    bool? isArchived,
    bool? isDefault,
    bool? autoSyncFamilyAllowance,
    int? statementDay,
    bool clearStatementDay = false,
    int? dueDay,
    bool clearDueDay = false,
    double? monthlyInstallment,
    double? targetAmount,
    DateTime? targetDate,
    bool clearTargetDate = false,
    double? investedCapital,
    String? unitCode,
    double? unitRate,
  }) {
    return BalanceAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      creditLimit: creditLimit ?? this.creditLimit,
      sortOrder: sortOrder ?? this.sortOrder,
      isArchived: isArchived ?? this.isArchived,
      isDefault: isDefault ?? this.isDefault,
      autoSyncFamilyAllowance:
          autoSyncFamilyAllowance ?? this.autoSyncFamilyAllowance,
      statementDay:
          clearStatementDay ? null : (statementDay ?? this.statementDay),
      dueDay: clearDueDay ? null : (dueDay ?? this.dueDay),
      monthlyInstallment: monthlyInstallment ?? this.monthlyInstallment,
      targetAmount: targetAmount ?? this.targetAmount,
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      investedCapital: investedCapital ?? this.investedCapital,
      unitCode: unitCode ?? this.unitCode,
      unitRate: unitRate ?? this.unitRate,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => <String, Object?>{
        if (includeId && id != null) 'id': id,
        'name': name,
        'kind_key': kind.key,
        'icon_key': iconKey,
        'color_value': colorValue,
        'credit_limit': creditLimit,
        'sort_order': sortOrder,
        'is_archived': isArchived ? 1 : 0,
        'is_default': isDefault ? 1 : 0,
        'auto_sync_family': autoSyncFamilyAllowance ? 1 : 0,
        'statement_day': statementDay,
        'due_day': dueDay,
        'monthly_installment': monthlyInstallment,
        'target_amount': targetAmount,
        'target_date': targetDate?.millisecondsSinceEpoch,
        'invested_capital': investedCapital,
        'unit_code': unitCode,
        'unit_rate': unitRate,
      };

  factory BalanceAccount.fromMap(Map<String, Object?> map) {
    final limitRaw = map['credit_limit'];
    final instRaw = map['monthly_installment'];
    final targetRaw = map['target_amount'];
    final capitalRaw = map['invested_capital'];
    final targetDateRaw = map['target_date'];
    final rateRaw = map['unit_rate'];
    return BalanceAccount(
      id: map['id'] as int?,
      name: (map['name'] as String?) ?? '',
      kind: BalanceAccountKind.fromKey(map['kind_key'] as String?),
      iconKey: (map['icon_key'] as String?) ?? CategoryPresets.fallbackIconKey,
      colorValue: (map['color_value'] as int?) ?? 0xFF0D9488,
      creditLimit: limitRaw is num ? limitRaw.toDouble() : 0.0,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      isArchived: ((map['is_archived'] as int?) ?? 0) == 1,
      isDefault: ((map['is_default'] as int?) ?? 0) == 1,
      autoSyncFamilyAllowance: ((map['auto_sync_family'] as int?) ?? 0) == 1,
      statementDay: map['statement_day'] as int?,
      dueDay: map['due_day'] as int?,
      monthlyInstallment: instRaw is num ? instRaw.toDouble() : 0.0,
      targetAmount: targetRaw is num ? targetRaw.toDouble() : 0.0,
      targetDate: targetDateRaw is int
          ? DateTime.fromMillisecondsSinceEpoch(targetDateRaw)
          : null,
      investedCapital: capitalRaw is num ? capitalRaw.toDouble() : 0.0,
      unitCode: (map['unit_code'] as String?) ?? AssetUnits.baseCode,
      unitRate: rateRaw is num && rateRaw > 0 ? rateRaw.toDouble() : 1.0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'kindKey': kind.key,
        'iconKey': iconKey,
        'colorValue': colorValue,
        'creditLimit': creditLimit,
        'sortOrder': sortOrder,
        'isArchived': isArchived,
        'isDefault': isDefault,
        'autoSyncFamilyAllowance': autoSyncFamilyAllowance,
        'statementDay': statementDay,
        'dueDay': dueDay,
        'monthlyInstallment': monthlyInstallment,
        'targetAmount': targetAmount,
        'targetDate': targetDate?.toIso8601String(),
        'investedCapital': investedCapital,
        'unitCode': unitCode,
        'unitRate': unitRate,
      };

  factory BalanceAccount.fromJson(Map<String, dynamic> json) {
    final limitRaw = json['creditLimit'];
    final instRaw = json['monthlyInstallment'];
    final targetRaw = json['targetAmount'];
    final capitalRaw = json['investedCapital'];
    final targetDateStr = json['targetDate'] as String?;
    final rateRaw = json['unitRate'];
    return BalanceAccount(
      id: json['id'] as int?,
      name: (json['name'] as String?) ?? '',
      kind: BalanceAccountKind.fromKey(json['kindKey'] as String?),
      iconKey: (json['iconKey'] as String?) ?? CategoryPresets.fallbackIconKey,
      colorValue: (json['colorValue'] as int?) ?? 0xFF0D9488,
      creditLimit: limitRaw is num ? limitRaw.toDouble() : 0.0,
      sortOrder: (json['sortOrder'] as int?) ?? 0,
      isArchived: json['isArchived'] == true,
      isDefault: json['isDefault'] == true,
      autoSyncFamilyAllowance: json['autoSyncFamilyAllowance'] == true,
      statementDay: (json['statementDay'] as num?)?.toInt(),
      dueDay: (json['dueDay'] as num?)?.toInt(),
      monthlyInstallment: instRaw is num ? instRaw.toDouble() : 0.0,
      targetAmount: targetRaw is num ? targetRaw.toDouble() : 0.0,
      targetDate: targetDateStr != null ? DateTime.tryParse(targetDateStr) : null,
      investedCapital: capitalRaw is num ? capitalRaw.toDouble() : 0.0,
      unitCode: (json['unitCode'] as String?) ?? AssetUnits.baseCode,
      unitRate: rateRaw is num && rateRaw > 0 ? rateRaw.toDouble() : 1.0,
    );
  }
}

/// One account's recorded value inside a [DailyBalanceSnapshot].
///
/// Snapshot fields preserve historical name, kind, credit limit, and conversion
/// unit/quantity even if an account is later renamed, modified, archived, or deleted.
class DailyBalanceEntry {
  const DailyBalanceEntry({
    this.id,
    this.snapshotId,
    required this.accountId,
    required this.accountNameSnapshot,
    required this.kindSnapshot,
    required this.amount,
    this.creditLimitSnapshot = 0.0,
    this.unitCode = AssetUnits.baseCode,
    this.unitQuantity,
    this.unitRateSnapshot = 1.0,
  });

  final int? id;
  final int? snapshotId;
  final int accountId;
  final String accountNameSnapshot;
  final BalanceAccountKind kindSnapshot;
  final double amount;
  final double creditLimitSnapshot;
  final String unitCode;
  final double? unitQuantity;
  final double unitRateSnapshot;

  /// Computed debt for a credit card: `max(0, limit - available)`.
  double get creditCardDebt =>
      kindSnapshot == BalanceAccountKind.creditCard && creditLimitSnapshot > 0
          ? math.max(0.0, creditLimitSnapshot - amount)
          : 0.0;

  /// Debt-to-limit utilization ratio in `[0.0, 1.0]`.
  double get creditUtilizationRatio =>
      kindSnapshot == BalanceAccountKind.creditCard && creditLimitSnapshot > 0
          ? (creditCardDebt / creditLimitSnapshot).clamp(0.0, 1.0)
          : 0.0;

  DailyBalanceEntry copyWith({
    int? id,
    int? snapshotId,
    int? accountId,
    String? accountNameSnapshot,
    BalanceAccountKind? kindSnapshot,
    double? amount,
    double? creditLimitSnapshot,
    String? unitCode,
    double? unitQuantity,
    bool clearUnitQuantity = false,
    double? unitRateSnapshot,
  }) {
    return DailyBalanceEntry(
      id: id ?? this.id,
      snapshotId: snapshotId ?? this.snapshotId,
      accountId: accountId ?? this.accountId,
      accountNameSnapshot: accountNameSnapshot ?? this.accountNameSnapshot,
      kindSnapshot: kindSnapshot ?? this.kindSnapshot,
      amount: amount ?? this.amount,
      creditLimitSnapshot: creditLimitSnapshot ?? this.creditLimitSnapshot,
      unitCode: unitCode ?? this.unitCode,
      unitQuantity:
          clearUnitQuantity ? null : (unitQuantity ?? this.unitQuantity),
      unitRateSnapshot: unitRateSnapshot ?? this.unitRateSnapshot,
    );
  }

  Map<String, Object?> toMap({
    bool includeId = false,
    int? overrideSnapshotId,
  }) =>
      <String, Object?>{
        if (includeId && id != null) 'id': id,
        'snapshot_id': overrideSnapshotId ?? snapshotId,
        'account_id': accountId,
        'account_name_snapshot': accountNameSnapshot,
        'kind_snapshot': kindSnapshot.key,
        'amount': amount,
        'credit_limit_snapshot': creditLimitSnapshot,
        'unit_code': unitCode,
        'unit_quantity': unitQuantity,
        'unit_rate_snapshot': unitRateSnapshot,
      };

  factory DailyBalanceEntry.fromMap(Map<String, Object?> map) {
    final amountRaw = map['amount'];
    final limitRaw = map['credit_limit_snapshot'];
    final qtyRaw = map['unit_quantity'];
    final rateRaw = map['unit_rate_snapshot'];
    return DailyBalanceEntry(
      id: map['id'] as int?,
      snapshotId: map['snapshot_id'] as int?,
      accountId: (map['account_id'] as int?) ?? 0,
      accountNameSnapshot: (map['account_name_snapshot'] as String?) ?? '',
      kindSnapshot: BalanceAccountKind.fromKey(map['kind_snapshot'] as String?),
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      creditLimitSnapshot: limitRaw is num ? limitRaw.toDouble() : 0.0,
      unitCode: (map['unit_code'] as String?) ?? AssetUnits.baseCode,
      unitQuantity: qtyRaw is num ? qtyRaw.toDouble() : null,
      unitRateSnapshot: rateRaw is num && rateRaw > 0 ? rateRaw.toDouble() : 1.0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'snapshotId': snapshotId,
        'accountId': accountId,
        'accountNameSnapshot': accountNameSnapshot,
        'kindSnapshot': kindSnapshot.key,
        'amount': amount,
        'creditLimitSnapshot': creditLimitSnapshot,
        'unitCode': unitCode,
        'unitQuantity': unitQuantity,
        'unitRateSnapshot': unitRateSnapshot,
      };

  factory DailyBalanceEntry.fromJson(Map<String, dynamic> json) {
    final amountRaw = json['amount'];
    final limitRaw = json['creditLimitSnapshot'];
    final qtyRaw = json['unitQuantity'];
    final rateRaw = json['unitRateSnapshot'];
    return DailyBalanceEntry(
      id: json['id'] as int?,
      snapshotId: json['snapshotId'] as int?,
      accountId: (json['accountId'] as int?) ?? 0,
      accountNameSnapshot: (json['accountNameSnapshot'] as String?) ?? '',
      kindSnapshot: BalanceAccountKind.fromKey(json['kindSnapshot'] as String?),
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      creditLimitSnapshot: limitRaw is num ? limitRaw.toDouble() : 0.0,
      unitCode: (json['unitCode'] as String?) ?? AssetUnits.baseCode,
      unitQuantity: qtyRaw is num ? qtyRaw.toDouble() : null,
      unitRateSnapshot: rateRaw is num && rateRaw > 0 ? rateRaw.toDouble() : 1.0,
    );
  }
}

/// Complete daily balance snapshot keyed uniquely by `YYYY-MM-DD`.
class DailyBalanceSnapshot {
  const DailyBalanceSnapshot({
    this.id,
    required this.dateKey,
    required this.date,
    this.note,
    required this.entries,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String dateKey;
  final DateTime date;
  final String? note;
  final List<DailyBalanceEntry> entries;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Sum of all non-credit-card accounts (signed accounts add/subtract directly).
  double get totalWithoutCreditCard => entries
      .where((e) => e.kindSnapshot != BalanceAccountKind.creditCard)
      .fold<double>(0.0, (sum, e) => sum + e.amount);

  double get totalCreditCardLimit => entries
      .where((e) => e.kindSnapshot == BalanceAccountKind.creditCard)
      .fold<double>(0.0, (sum, e) => sum + e.creditLimitSnapshot);

  double get totalCreditCardAvailable => entries
      .where((e) => e.kindSnapshot == BalanceAccountKind.creditCard)
      .fold<double>(0.0, (sum, e) => sum + e.amount);

  double get totalCreditCardDebt => entries
      .where((e) => e.kindSnapshot == BalanceAccountKind.creditCard)
      .fold<double>(0.0, (sum, e) => sum + e.creditCardDebt);

  /// Final net balance: non-credit-card total minus total credit card debt.
  double get finalNetTotal => totalWithoutCreditCard - totalCreditCardDebt;

  DailyBalanceEntry? entryForAccount(int accountId) {
    for (final e in entries) {
      if (e.accountId == accountId) return e;
    }
    return null;
  }

  double valueForAccount(int accountId) => entryForAccount(accountId)?.amount ?? 0.0;

  static String formatDateKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static DateTime dateFromKey(String dateKey) {
    final parts = dateKey.split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    return DateTime.now();
  }

  DailyBalanceSnapshot copyWith({
    int? id,
    String? dateKey,
    DateTime? date,
    String? note,
    bool clearNote = false,
    List<DailyBalanceEntry>? entries,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DailyBalanceSnapshot(
      id: id ?? this.id,
      dateKey: dateKey ?? this.dateKey,
      date: date ?? this.date,
      note: clearNote ? null : (note ?? this.note),
      entries: entries ?? this.entries,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'dateKey': dateKey,
        'date': date.toIso8601String(),
        'note': note,
        'entries': entries.map((e) => e.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory DailyBalanceSnapshot.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final date = DateTime.tryParse((json['date'] as String?) ?? '') ?? now;
    final dateKey = (json['dateKey'] as String?) ?? formatDateKey(date);
    final rawEntries = json['entries'];
    final entries = rawEntries is List
        ? rawEntries
            .whereType<Map<String, dynamic>>()
            .map(DailyBalanceEntry.fromJson)
            .toList()
        : <DailyBalanceEntry>[];
    return DailyBalanceSnapshot(
      id: json['id'] as int?,
      dateKey: dateKey,
      date: DateTime(date.year, date.month, date.day),
      note: json['note'] as String?,
      entries: entries,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ?? now,
    );
  }
}
