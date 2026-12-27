import 'package:masarify/core/utils/date_period_calculator.dart';

/// Recurrence schedule frequency for fixed expenses and subscriptions.
enum RecurrenceFrequency {
  daily('daily', 'يومي', 30.0),
  weekly('weekly', 'أسبوعي', 4.33),
  monthly('monthly', 'شهري', 1.0),
  yearly('yearly', 'سنوي', 1.0 / 12.0);

  const RecurrenceFrequency(this.key, this.labelAr, this.monthlyMultiplier);

  final String key;
  final String labelAr;
  final double monthlyMultiplier;

  static RecurrenceFrequency fromKey(String? key) {
    return RecurrenceFrequency.values.firstWhere(
      (f) => f.key == key,
      orElse: () => RecurrenceFrequency.monthly,
    );
  }
}

/// Persisted recurring expense or subscription rule (SQLite v5).
class RecurringExpenseModel {
  const RecurringExpenseModel({
    this.id,
    required this.title,
    required this.amount,
    required this.categoryId,
    this.frequency = RecurrenceFrequency.monthly,
    this.dayOfMonth = 1,
    this.note,
    this.autoLog = true,
    this.isActive = true,
    required this.nextDueDate,
    this.lastLoggedDate,
    required this.createdAt,
  });

  final int? id;
  final String title;
  final double amount;
  final int categoryId;
  final RecurrenceFrequency frequency;
  final int dayOfMonth;
  final String? note;
  final bool autoLog;
  final bool isActive;
  final DateTime nextDueDate;
  final DateTime? lastLoggedDate;
  final DateTime createdAt;

  double get monthlyEquivalent => amount * frequency.monthlyMultiplier;

  /// Advances [from] by one recurrence period, clamping month-end days safely.
  DateTime advanceDate(DateTime from) {
    final safeDay = dayOfMonth.clamp(1, 31);
    return switch (frequency) {
      RecurrenceFrequency.daily => DateTime(from.year, from.month, from.day + 1),
      RecurrenceFrequency.weekly => DateTime(from.year, from.month, from.day + 7),
      RecurrenceFrequency.monthly => () {
          final nextMonthStart = DateTime(from.year, from.month + 1, 1);
          final maxDay = DatePeriodCalculator.daysInMonth(
            nextMonthStart.year,
            nextMonthStart.month,
          );
          final targetDay = safeDay > maxDay ? maxDay : safeDay;
          return DateTime(nextMonthStart.year, nextMonthStart.month, targetDay);
        }(),
      RecurrenceFrequency.yearly => () {
          final nextYear = from.year + 1;
          final maxDay = DatePeriodCalculator.daysInMonth(nextYear, from.month);
          final targetDay = safeDay > maxDay ? maxDay : safeDay;
          return DateTime(nextYear, from.month, targetDay);
        }(),
    };
  }

  RecurringExpenseModel copyWith({
    int? id,
    String? title,
    double? amount,
    int? categoryId,
    RecurrenceFrequency? frequency,
    int? dayOfMonth,
    String? note,
    bool clearNote = false,
    bool? autoLog,
    bool? isActive,
    DateTime? nextDueDate,
    DateTime? lastLoggedDate,
    bool clearLastLoggedDate = false,
    DateTime? createdAt,
  }) {
    return RecurringExpenseModel(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      frequency: frequency ?? this.frequency,
      dayOfMonth: (dayOfMonth ?? this.dayOfMonth).clamp(1, 31),
      note: clearNote ? null : (note ?? this.note),
      autoLog: autoLog ?? this.autoLog,
      isActive: isActive ?? this.isActive,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      lastLoggedDate:
          clearLastLoggedDate ? null : (lastLoggedDate ?? this.lastLoggedDate),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) => <String, Object?>{
        if (includeId && id != null) 'id': id,
        'title': title,
        'amount': amount,
        'category_id': categoryId,
        'frequency_key': frequency.key,
        'day_of_month': dayOfMonth.clamp(1, 31),
        'note': note,
        'auto_log': autoLog ? 1 : 0,
        'is_active': isActive ? 1 : 0,
        'next_due_date': DateTime(
          nextDueDate.year,
          nextDueDate.month,
          nextDueDate.day,
        ).millisecondsSinceEpoch,
        'last_logged_date': lastLoggedDate == null
            ? null
            : DateTime(
                lastLoggedDate!.year,
                lastLoggedDate!.month,
                lastLoggedDate!.day,
              ).millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory RecurringExpenseModel.fromMap(Map<String, Object?> map) {
    final amountRaw = map['amount'];
    final lastRaw = map['last_logged_date'];
    return RecurringExpenseModel(
      id: map['id'] as int?,
      title: (map['title'] as String?) ?? '',
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      categoryId: (map['category_id'] as int?) ?? 0,
      frequency: RecurrenceFrequency.fromKey(map['frequency_key'] as String?),
      dayOfMonth: ((map['day_of_month'] as int?) ?? 1).clamp(1, 31),
      note: map['note'] as String?,
      autoLog: ((map['auto_log'] as int?) ?? 1) == 1,
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      nextDueDate: DateTime.fromMillisecondsSinceEpoch(
        (map['next_due_date'] as int?) ?? 0,
      ),
      lastLoggedDate: lastRaw is int
          ? DateTime.fromMillisecondsSinceEpoch(lastRaw)
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'amount': amount,
        'categoryId': categoryId,
        'frequencyKey': frequency.key,
        'dayOfMonth': dayOfMonth,
        'note': note,
        'autoLog': autoLog,
        'isActive': isActive,
        'nextDueDate': nextDueDate.toIso8601String(),
        'lastLoggedDate': lastLoggedDate?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory RecurringExpenseModel.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final amountRaw = json['amount'];
    final lastStr = json['lastLoggedDate'] as String?;
    return RecurringExpenseModel(
      id: json['id'] as int?,
      title: (json['title'] as String?) ?? '',
      amount: amountRaw is num ? amountRaw.toDouble() : 0.0,
      categoryId: (json['categoryId'] as int?) ?? 0,
      frequency: RecurrenceFrequency.fromKey(json['frequencyKey'] as String?),
      dayOfMonth: ((json['dayOfMonth'] as num?)?.toInt() ?? 1).clamp(1, 31),
      note: json['note'] as String?,
      autoLog: json['autoLog'] != false,
      isActive: json['isActive'] != false,
      nextDueDate: DateTime.tryParse((json['nextDueDate'] as String?) ?? '') ??
          DateTime(now.year, now.month, now.day),
      lastLoggedDate: lastStr != null ? DateTime.tryParse(lastStr) : null,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
    );
  }
}
