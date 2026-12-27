import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/constants/asset_units.dart';
import 'package:masarify/core/receipts/receipt_parser.dart';
import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';

void main() {
  tearDown(() {
    CurrencyFormatter.privacyMode = false;
  });

  group('ReceiptParser', () {
    test('parses Arabic receipt with Arabic-Indic digits and ignores phones/dates', () {
      const sample = '''
سوبر ماركت النور
التاريخ: ٢٠٢٦/١٢/٢٠
هاتف: ٠١٠١٢٣٤٥٦٧٨
خبز وألبان ٤٥.٥٠
زيت طعام ١٢٠
المجموع الفرعي ١٦٥.٥٠
الضريبة ٢٣.١٧
الإجمالي ١٨٨.٦٧
''';
      final result = ReceiptParser.parse(sample);
      expect(result.detectedAmount, 188.67);
      expect(result.detectedTitle, 'سوبر ماركت النور');
      expect(result.detectedDate, DateTime(2026, 12, 20));
      expect(result.candidateAmounts.first, 188.67);
      expect(result.candidateAmounts.length, lessThanOrEqualTo(5));
      expect(result.candidateAmounts.contains(1012345678), isFalse);
    });

    test('parses English receipt prioritizing Grand Total over Subtotal/Tax/Cash', () {
      const sample = '''
Carrefour Egypt
Invoice #99887766
Date: 15-11-2026
Subtotal 400.00
VAT 56.00
Discount 20.00
Grand Total 436.00
Cash 500.00
Change 64.00
''';
      final result = ReceiptParser.parse(sample);
      expect(result.detectedAmount, 436.00);
      expect(result.detectedTitle, 'Carrefour Egypt');
      expect(result.detectedDate, DateTime(2026, 11, 15));
      expect(result.candidateAmounts.first, 436.00);
      expect(result.candidateAmounts.length, lessThanOrEqualTo(5));
    });
  });

  group('BudgetCalculator.evaluateCategoryBudgets', () {
    test('classifies safe/warning80/exceeded100, sorts by severity, skips archived and zero budget', () {
      const categories = <CategoryModel>[
        CategoryModel(id: 1, name: 'أكل', iconKey: 'food', colorValue: 0xFF000000, monthlyBudget: 1000),
        CategoryModel(id: 2, name: 'مواصلات', iconKey: 'car', colorValue: 0xFF000000, monthlyBudget: 500),
        CategoryModel(id: 3, name: 'باقة', iconKey: 'wifi', colorValue: 0xFF000000, monthlyBudget: 200),
        CategoryModel(id: 4, name: 'أخرى', iconKey: 'other', colorValue: 0xFF000000, monthlyBudget: 0),
        CategoryModel(id: 5, name: 'قديم', iconKey: 'other', colorValue: 0xFF000000, monthlyBudget: 100, isArchived: true),
      ];
      final spent = <int, double>{1: 850, 2: 600, 3: 50, 4: 999, 5: 200};

      final alerts = BudgetCalculator.evaluateCategoryBudgets(categories, spent);
      expect(alerts.map((a) => a.category.id).toList(), <int>[2, 1, 3]);
      expect(alerts[0].status, CategoryBudgetStatus.exceeded100);
      expect(alerts[0].remaining, -100);
      expect(alerts[1].status, CategoryBudgetStatus.warning80);
      expect(alerts[1].percent, 85);
      expect(alerts[2].status, CategoryBudgetStatus.safe);
    });
  });

  group('AssetUnits.effectiveRate', () {
    test('resolves BASE=1, global override > account fallback > preset default', () {
      expect(AssetUnits.effectiveRate('BASE', <String, double>{'USD': 52}), 1.0);
      expect(
        AssetUnits.effectiveRate(
          'USD',
          <String, double>{'USD': 52.5},
          fallbackRate: 49.0,
        ),
        52.5,
      );
      expect(
        AssetUnits.effectiveRate(
          'USD',
          const <String, double>{},
          fallbackRate: 49.0,
        ),
        49.0,
      );
      expect(
        AssetUnits.effectiveRate('GOLD_21', const <String, double>{}),
        AssetUnits.byCode('GOLD_21').defaultRate,
      );
    });
  });

  group('RecurringExpenseModel.advanceDate', () {
    test('advances daily, weekly, monthly with month-end clamping, and yearly', () {
      final base = DateTime(2026, 1, 31);
      final monthly = RecurringExpenseModel(
        title: 'إيجار',
        amount: 3000,
        categoryId: 1,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 31,
        nextDueDate: base,
        createdAt: base,
      );
      expect(monthly.advanceDate(base), DateTime(2026, 2, 28));
      expect(monthly.advanceDate(DateTime(2024, 1, 31)), DateTime(2024, 2, 29));

      final daily = monthly.copyWith(frequency: RecurrenceFrequency.daily);
      expect(daily.advanceDate(DateTime(2026, 12, 31)), DateTime(2027, 1, 1));

      final weekly = monthly.copyWith(frequency: RecurrenceFrequency.weekly);
      expect(weekly.advanceDate(DateTime(2026, 12, 20)), DateTime(2026, 12, 27));

      final yearly = monthly.copyWith(
        frequency: RecurrenceFrequency.yearly,
        dayOfMonth: 29,
      );
      expect(yearly.advanceDate(DateTime(2024, 2, 29)), DateTime(2025, 2, 28));
    });
  });

  group('CurrencyFormatter.privacyMode', () {
    test('masks formatted outputs when privacyMode is enabled unless respectPrivacy is false', () {
      CurrencyFormatter.privacyMode = true;
      expect(CurrencyFormatter.format(1250, symbol: 'ج.م'), '•••• ج.م');
      expect(CurrencyFormatter.format(1250, symbol: ''), '••••');
      expect(CurrencyFormatter.formatNumber(1250), '••••');
      expect(CurrencyFormatter.formatCompact(15000), '•••');

      expect(
        CurrencyFormatter.format(1250, symbol: 'ج.م', respectPrivacy: false),
        '1,250 ج.م',
      );
      expect(
        CurrencyFormatter.formatNumber(1250, respectPrivacy: false),
        '1,250',
      );
      expect(
        CurrencyFormatter.formatCompact(15000, respectPrivacy: false),
        contains('15'),
      );
    });
  });
}
