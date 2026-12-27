import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/period_range.dart';

void main() {
  group('DatePeriodCalculator', () {
    test('daily range is half-open [day, day+1)', () {
      final range = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 12, 26, 18, 45),
        PeriodType.daily,
      );
      expect(range.start, DateTime(2026, 12, 26));
      expect(range.end, DateTime(2026, 12, 27));
      expect(range.contains(DateTime(2026, 12, 26, 23, 59, 59)), isTrue);
      expect(range.contains(DateTime(2026, 12, 27, 0, 0, 0)), isFalse);
    });

    test('weekly range honors Saturday, Sunday, and Monday starts', () {
      // 2026-12-26 is Saturday.
      final satStart = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 12, 28), // Monday
        PeriodType.weekly,
        weekStartDay: DateTime.saturday,
      );
      expect(satStart.start, DateTime(2026, 12, 26));
      expect(satStart.end, DateTime(2027, 1, 2));

      final sunStart = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 12, 28),
        PeriodType.weekly,
        weekStartDay: DateTime.sunday,
      );
      expect(sunStart.start, DateTime(2026, 12, 27));
      expect(sunStart.end, DateTime(2027, 1, 3));

      final monStart = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 12, 28),
        PeriodType.weekly,
        weekStartDay: DateTime.monday,
      );
      expect(monStart.start, DateTime(2026, 12, 28));
      expect(monStart.end, DateTime(2027, 1, 4));
    });

    test('monthly range with monthStartDay = 1', () {
      final range = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 12, 26),
        PeriodType.monthly,
        monthStartDay: 1,
      );
      expect(range.start, DateTime(2026, 12, 1));
      expect(range.end, DateTime(2027, 1, 1));
      expect(
        DatePeriodCalculator.formatPeriodLabel(range, monthStartDay: 1),
        'ديسمبر 2026',
      );
    });

    test('monthly range with monthStartDay = 25 before and after start day', () {
      final onOrAfter = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 12, 26),
        PeriodType.monthly,
        monthStartDay: 25,
      );
      expect(onOrAfter.start, DateTime(2026, 12, 25));
      expect(onOrAfter.end, DateTime(2027, 1, 25));

      final before = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 12, 10),
        PeriodType.monthly,
        monthStartDay: 25,
      );
      expect(before.start, DateTime(2026, 11, 25));
      expect(before.end, DateTime(2026, 12, 25));
    });

    test('clamps monthStartDay = 31 safely across February non-leap & leap years without drift', () {
      // Non-leap year 2026: Feb has 28 days.
      final jan2026 = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 1, 31),
        PeriodType.monthly,
        monthStartDay: 31,
      );
      expect(jan2026.start, DateTime(2026, 1, 31));
      expect(jan2026.end, DateTime(2026, 2, 28));

      final feb2026 = DatePeriodCalculator.nextPeriod(jan2026, monthStartDay: 31);
      expect(feb2026.start, DateTime(2026, 2, 28));
      expect(feb2026.end, DateTime(2026, 3, 31));

      final mar2026 = DatePeriodCalculator.nextPeriod(feb2026, monthStartDay: 31);
      expect(mar2026.start, DateTime(2026, 3, 31));
      expect(mar2026.end, DateTime(2026, 4, 30));

      final apr2026 = DatePeriodCalculator.nextPeriod(mar2026, monthStartDay: 31);
      expect(apr2026.start, DateTime(2026, 4, 30));
      expect(apr2026.end, DateTime(2026, 5, 31));

      final backToJan = DatePeriodCalculator.previousPeriod(feb2026, monthStartDay: 31);
      expect(backToJan, jan2026);

      // Leap year 2024: Feb has 29 days.
      final jan2024 = DatePeriodCalculator.rangeForDate(
        DateTime(2024, 1, 31),
        PeriodType.monthly,
        monthStartDay: 31,
      );
      expect(jan2024.end, DateTime(2024, 2, 29));
      final feb2024 = DatePeriodCalculator.nextPeriod(jan2024, monthStartDay: 31);
      expect(feb2024.start, DateTime(2024, 2, 29));
      expect(feb2024.end, DateTime(2024, 3, 31));
    });

    test('monthly range with monthStartDay = 15 and 28', () {
      final r15 = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 5, 14),
        PeriodType.monthly,
        monthStartDay: 15,
      );
      expect(r15.start, DateTime(2026, 4, 15));
      expect(r15.end, DateTime(2026, 5, 15));

      final r28 = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 2, 28),
        PeriodType.monthly,
        monthStartDay: 28,
      );
      expect(r28.start, DateTime(2026, 2, 28));
      expect(r28.end, DateTime(2026, 3, 28));
    });

    test('yearly range covers full Gregorian year', () {
      final range = DatePeriodCalculator.rangeForDate(
        DateTime(2026, 6, 15),
        PeriodType.yearly,
      );
      expect(range.start, DateTime(2026, 1, 1));
      expect(range.end, DateTime(2027, 1, 1));
      expect(DatePeriodCalculator.previousPeriod(range).start, DateTime(2025, 1, 1));
      expect(DatePeriodCalculator.nextPeriod(range).start, DateTime(2027, 1, 1));
    });
  });
}
