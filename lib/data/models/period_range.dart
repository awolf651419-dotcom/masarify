/// Supported reporting / viewing period types.
enum PeriodType {
  daily,
  weekly,
  monthly,
  yearly;

  String get labelAr {
    switch (this) {
      case PeriodType.daily:
        return 'يومي';
      case PeriodType.weekly:
        return 'أسبوعي';
      case PeriodType.monthly:
        return 'شهري';
      case PeriodType.yearly:
        return 'سنوي';
    }
  }

  String get key => name;

  static PeriodType fromKey(String key) {
    return PeriodType.values.firstWhere(
      (p) => p.name == key,
      orElse: () => PeriodType.monthly,
    );
  }
}

/// Half-open local date interval `[start, end)` representing a viewing period.
class DatePeriodRange {
  DatePeriodRange({
    required this.type,
    required DateTime start,
    required DateTime end,
  })  : start = DateTime(start.year, start.month, start.day),
        end = DateTime(end.year, end.month, end.day);

  final PeriodType type;

  /// Inclusive start date at local midnight (`00:00:00`).
  final DateTime start;

  /// Exclusive end date at local midnight (`00:00:00`).
  final DateTime end;

  /// Last calendar day included in this period.
  DateTime get inclusiveEnd => DateTime(end.year, end.month, end.day - 1);

  /// Number of calendar days covered by this period.
  int get dayCount {
    final startUtc = DateTime.utc(start.year, start.month, start.day);
    final endUtc = DateTime.utc(end.year, end.month, end.day);
    return endUtc.difference(startUtc).inDays.clamp(1, 3660);
  }

  /// Returns `true` if [date] falls inside `[start, end)`.
  bool contains(DateTime date) {
    return !date.isBefore(start) && date.isBefore(end);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DatePeriodRange &&
        other.type == type &&
        other.start == start &&
        other.end == end;
  }

  @override
  int get hashCode => Object.hash(type, start, end);

  @override
  String toString() =>
      'DatePeriodRange($type, ${start.toIso8601String()}..${end.toIso8601String()})';
}
