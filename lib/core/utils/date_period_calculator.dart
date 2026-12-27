import 'package:masarify/data/models/period_range.dart';

/// Pure-Dart date-range calculator supporting custom month and week start days.
///
/// All ranges use half-open `[start, end)` local midnight intervals so
/// boundaries never overlap or drop timestamps near `23:59:59`.
class DatePeriodCalculator {
  DatePeriodCalculator._();

  static const List<String> arabicMonths = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const List<String> arabicWeekdays = <String>[
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// Returns the number of days in the given Gregorian [year] and [month].
  static int daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  /// Adds [delta] months to `(year, month)` cleanly across year boundaries.
  static ({int year, int month}) _addMonths(int year, int month, int delta) {
    final totalMonths = year * 12 + (month - 1) + delta;
    final newYear = totalMonths ~/ 12;
    final newMonth = (totalMonths % 12) + 1;
    return (year: newYear, month: newMonth);
  }

  /// Returns the clamped start date of a custom monthly cycle for `(year, month)`.
  static DateTime _effectiveMonthStart(int year, int month, int monthStartDay) {
    final safeStartDay = monthStartDay.clamp(1, 31);
    final maxDay = daysInMonth(year, month);
    final day = safeStartDay > maxDay ? maxDay : safeStartDay;
    return DateTime(year, month, day);
  }

  /// Computes the period range containing [anchor].
  static DatePeriodRange rangeForDate(
    DateTime anchor,
    PeriodType type, {
    int monthStartDay = 1,
    int weekStartDay = DateTime.saturday,
  }) {
    final a = DateTime(anchor.year, anchor.month, anchor.day);

    switch (type) {
      case PeriodType.daily:
        return DatePeriodRange(
          type: PeriodType.daily,
          start: a,
          end: DateTime(a.year, a.month, a.day + 1),
        );

      case PeriodType.weekly:
        final daysSince = (a.weekday - weekStartDay + 7) % 7;
        final start = DateTime(a.year, a.month, a.day - daysSince);
        final end = DateTime(start.year, start.month, start.day + 7);
        return DatePeriodRange(
          type: PeriodType.weekly,
          start: start,
          end: end,
        );

      case PeriodType.monthly:
        final safeDay = monthStartDay.clamp(1, 31);
        final curStart = _effectiveMonthStart(a.year, a.month, safeDay);
        if (!a.isBefore(curStart)) {
          final next = _addMonths(a.year, a.month, 1);
          final end = _effectiveMonthStart(next.year, next.month, safeDay);
          return DatePeriodRange(
            type: PeriodType.monthly,
            start: curStart,
            end: end,
          );
        } else {
          final prev = _addMonths(a.year, a.month, -1);
          final start = _effectiveMonthStart(prev.year, prev.month, safeDay);
          return DatePeriodRange(
            type: PeriodType.monthly,
            start: start,
            end: curStart,
          );
        }

      case PeriodType.yearly:
        return DatePeriodRange(
          type: PeriodType.yearly,
          start: DateTime(a.year, 1, 1),
          end: DateTime(a.year + 1, 1, 1),
        );
    }
  }

  /// Steps to the immediately preceding period without drift.
  static DatePeriodRange previousPeriod(
    DatePeriodRange current, {
    int monthStartDay = 1,
    int weekStartDay = DateTime.saturday,
  }) {
    switch (current.type) {
      case PeriodType.daily:
        final start = DateTime(
          current.start.year,
          current.start.month,
          current.start.day - 1,
        );
        return DatePeriodRange(
          type: PeriodType.daily,
          start: start,
          end: current.start,
        );

      case PeriodType.weekly:
        final start = DateTime(
          current.start.year,
          current.start.month,
          current.start.day - 7,
        );
        return DatePeriodRange(
          type: PeriodType.weekly,
          start: start,
          end: current.start,
        );

      case PeriodType.monthly:
        final safeDay = monthStartDay.clamp(1, 31);
        final prev = _addMonths(current.start.year, current.start.month, -1);
        final start = _effectiveMonthStart(prev.year, prev.month, safeDay);
        final end = _effectiveMonthStart(
          current.start.year,
          current.start.month,
          safeDay,
        );
        return DatePeriodRange(
          type: PeriodType.monthly,
          start: start,
          end: end,
        );

      case PeriodType.yearly:
        return DatePeriodRange(
          type: PeriodType.yearly,
          start: DateTime(current.start.year - 1, 1, 1),
          end: DateTime(current.start.year, 1, 1),
        );
    }
  }

  /// Steps to the immediately following period without drift.
  static DatePeriodRange nextPeriod(
    DatePeriodRange current, {
    int monthStartDay = 1,
    int weekStartDay = DateTime.saturday,
  }) {
    switch (current.type) {
      case PeriodType.daily:
        final start = current.end;
        return DatePeriodRange(
          type: PeriodType.daily,
          start: start,
          end: DateTime(start.year, start.month, start.day + 1),
        );

      case PeriodType.weekly:
        final start = current.end;
        return DatePeriodRange(
          type: PeriodType.weekly,
          start: start,
          end: DateTime(start.year, start.month, start.day + 7),
        );

      case PeriodType.monthly:
        final safeDay = monthStartDay.clamp(1, 31);
        final next = _addMonths(current.start.year, current.start.month, 1);
        final afterNext =
            _addMonths(current.start.year, current.start.month, 2);
        final start = _effectiveMonthStart(next.year, next.month, safeDay);
        final end =
            _effectiveMonthStart(afterNext.year, afterNext.month, safeDay);
        return DatePeriodRange(
          type: PeriodType.monthly,
          start: start,
          end: end,
        );

      case PeriodType.yearly:
        return DatePeriodRange(
          type: PeriodType.yearly,
          start: DateTime(current.start.year + 1, 1, 1),
          end: DateTime(current.start.year + 2, 1, 1),
        );
    }
  }

  /// Returns an Arabic display label for [range] using Western digits (`0-9`).
  static String formatPeriodLabel(
    DatePeriodRange range, {
    int monthStartDay = 1,
  }) {
    switch (range.type) {
      case PeriodType.daily:
        final weekday = arabicWeekdays[range.start.weekday - 1];
        final month = arabicMonths[range.start.month - 1];
        return '$weekday، ${range.start.day} $month ${range.start.year}';

      case PeriodType.weekly:
        return _formatDateSpan(range.start, range.inclusiveEnd);

      case PeriodType.monthly:
        if (monthStartDay == 1 && range.start.day == 1) {
          final month = arabicMonths[range.start.month - 1];
          return '$month ${range.start.year}';
        }
        return _formatDateSpan(range.start, range.inclusiveEnd);

      case PeriodType.yearly:
        return '${range.start.year}';
    }
  }

  /// Returns a compact Arabic date label like `26 ديسمبر 2026`.
  static String formatShortDate(DateTime date, {bool includeYear = true}) {
    final month = arabicMonths[date.month - 1];
    if (includeYear) {
      return '${date.day} $month ${date.year}';
    }
    return '${date.day} $month';
  }

  /// Returns `اليوم`, `أمس`, or a readable Arabic weekday + date header.
  static String formatDayHeader(DateTime date, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final t = DateTime(today.year, today.month, today.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = t.difference(d).inDays;
    if (diff == 0) {
      return 'اليوم · ${formatShortDate(d, includeYear: false)}';
    }
    if (diff == 1) {
      return 'أمس · ${formatShortDate(d, includeYear: false)}';
    }
    final weekday = arabicWeekdays[d.weekday - 1];
    final includeYear = d.year != t.year;
    return '$weekday، ${formatShortDate(d, includeYear: includeYear)}';
  }

  /// Returns a 12-hour Arabic time string (e.g. `02:30 م`).
  static String formatTime(DateTime date) {
    final period = date.hour >= 12 ? 'م' : 'ص';
    var hour12 = date.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour12:$minute $period';
  }

  /// Returns the Arabic name for a weekday constant (`DateTime.saturday`, etc.).
  static String weekdayName(int weekday) {
    return arabicWeekdays[(weekday - 1).clamp(0, 6)];
  }

  static String _formatDateSpan(DateTime start, DateTime end) {
    final startMonth = arabicMonths[start.month - 1];
    final endMonth = arabicMonths[end.month - 1];
    if (start.year == end.year) {
      if (start.month == end.month) {
        return '${start.day} – ${end.day} $endMonth ${end.year}';
      }
      return '${start.day} $startMonth – ${end.day} $endMonth ${end.year}';
    }
    return '${start.day} $startMonth ${start.year} – ${end.day} $endMonth ${end.year}';
  }
}
