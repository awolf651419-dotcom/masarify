import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/backup/auto_backup_service.dart';
import 'package:masarify/core/export/expense_report_exporter.dart';
import 'package:masarify/core/notifications/bank_notification_parser.dart';
import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/expense_report_analytics.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/data/models/recurring_expense_model.dart';
import 'package:masarify/state/expenses_provider.dart';

void main() {
  tearDown(() {
    CurrencyFormatter.privacyMode = false;
  });

  const sampleCategories = <CategoryModel>[
    CategoryModel(id: 1, name: 'مواصلات', iconKey: 'bus', colorValue: 0xFF2563EB),
    CategoryModel(id: 2, name: 'أكل', iconKey: 'food', colorValue: 0xFFEA580C, monthlyBudget: 1000),
    CategoryModel(id: 3, name: 'باقة', iconKey: 'wifi', colorValue: 0xFF7C3AED),
    CategoryModel(id: 4, name: 'خدمات', iconKey: 'services', colorValue: 0xFF0891B2),
    CategoryModel(id: 5, name: 'أخرى', iconKey: 'other', colorValue: 0xFF64748B),
  ];

  group('BankNotificationParser', () {
    test('parses Vodafone Cash transfer sent (expense) and ignores phone number', () {
      final parsed = BankNotificationParser.parse(
        title: 'VF-Cash',
        body: 'تم تحويل مبلغ 250 جنيه لرقم 01012345678 بنجاح. رصيدك الحالي 1,750.50 جنيه.',
        receivedAt: DateTime(2026, 12, 28, 10, 30),
      );
      expect(parsed, isNotNull);
      expect(parsed!.sourceLabel, 'فودافون كاش');
      expect(parsed.kind, CapturedTransactionKind.expense);
      expect(parsed.amount, 250.0);
      expect(parsed.remainingBalance, 1750.50);
    });

    test('parses Vodafone Cash received transfer (income)', () {
      final parsed = BankNotificationParser.parse(
        title: 'فودافون كاش',
        body: 'تم استلام مبلغ 1,200 ج.م من رقم 01099887766. الرصيد الحالي 2,950 ج.م',
        receivedAt: DateTime(2026, 12, 28, 11, 0),
      );
      expect(parsed, isNotNull);
      expect(parsed!.kind, CapturedTransactionKind.income);
      expect(parsed.amount, 1200.0);
      expect(parsed.remainingBalance, 2950.0);
    });

    test('parses InstaPay Arabic incoming transfer as income', () {
      final parsed = BankNotificationParser.parse(
        title: 'InstaPay',
        body: 'تم تحويل مبلغ 500 جنيه إليك من أحمد علي عبر إنستاباي',
        packageName: 'com.egyptianbanks.instapay',
        receivedAt: DateTime(2026, 12, 28, 12, 15),
      );
      expect(parsed, isNotNull);
      expect(parsed!.sourceLabel, 'إنستاباي');
      expect(parsed.kind, CapturedTransactionKind.income);
      expect(parsed.amount, 500.0);
    });

    test('parses English CIB credit card purchase with remaining balance separated', () {
      final parsed = BankNotificationParser.parse(
        title: 'CIB',
        body: 'Your card ending 4321 was debited EGP 436.50 at Carrefour Egypt. Avail bal EGP 14,563.50.',
        receivedAt: DateTime(2026, 12, 28, 14, 20),
      );
      expect(parsed, isNotNull);
      expect(parsed!.sourceLabel, 'CIB');
      expect(parsed.kind, CapturedTransactionKind.expense);
      expect(parsed.amount, 436.50);
      expect(parsed.remainingBalance, 14563.50);
      expect(parsed.merchantName.toLowerCase(), contains('carrefour'));
      expect(
        BankNotificationParser.suggestCategoryId(parsed, sampleCategories),
        2, // أكل
      );
    });

    test('parses Arabic-Indic digits and suggests transport category for Uber', () {
      final parsed = BankNotificationParser.parse(
        title: 'البنك الأهلي',
        body: 'تم خصم ١٬٢٥٠٫٥٠ ج.م لدى أوبر مصر من بطاقة ١٢٣٤ الرصيد المتاح ٨٬٧٤٩٫٥٠ ج.م',
        receivedAt: DateTime(2026, 12, 28, 16, 45),
      );
      expect(parsed, isNotNull);
      expect(parsed!.sourceLabel, 'البنك الأهلي');
      expect(parsed.kind, CapturedTransactionKind.expense);
      expect(parsed.amount, 1250.50);
      expect(parsed.remainingBalance, 8749.50);
      expect(
        BankNotificationParser.suggestCategoryId(parsed, sampleCategories),
        1, // مواصلات
      );
    });

    test('rejects OTP verification codes', () {
      final otp = BankNotificationParser.parse(
        title: 'NBE',
        body: 'Your OTP verification code is 483920. Do not share this code.',
      );
      expect(otp, isNull);
    });

    test('produces deterministic fingerprint for duplicate notifications in same minute', () {
      final t = DateTime(2026, 12, 28, 18, 10, 5);
      final t2 = DateTime(2026, 12, 28, 18, 10, 40);
      final p1 = BankNotificationParser.parse(
        title: 'InstaPay',
        body: 'You sent EGP 300.00 to Mohamed.',
        receivedAt: t,
      );
      final p2 = BankNotificationParser.parse(
        title: 'InstaPay',
        body: 'You sent EGP 300.00 to Mohamed.',
        receivedAt: t2,
      );
      expect(p1, isNotNull);
      expect(p2, isNotNull);
      expect(p1!.fingerprint, p2!.fingerprint);
    });
  });

  group('ExpenseReportAnalytics', () {
    test('computes month-over-month deltas, category rankings, and end-of-period forecast', () {
      final now = DateTime(2026, 12, 15, 12, 0);
      final currentRange = DatePeriodRange(
        type: PeriodType.monthly,
        start: DateTime(2026, 12, 1),
        end: DateTime(2027, 1, 1),
      );
      final prevRange = DatePeriodRange(
        type: PeriodType.monthly,
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 12, 1),
      );
      final byId = <int, CategoryModel>{
        for (final c in sampleCategories) c.id!: c,
      };
      final currentExpenses = <ExpenseModel>[
        ExpenseModel(
          id: 1,
          amount: 1200,
          categoryId: 2,
          title: 'سوبرماركت',
          date: DateTime(2026, 12, 10),
          createdAt: now,
          updatedAt: now,
        ),
        ExpenseModel(
          id: 2,
          amount: 300,
          categoryId: 1,
          title: 'مواصلات',
          date: DateTime(2026, 12, 12),
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final prevExpenses = <ExpenseModel>[
        ExpenseModel(
          id: 3,
          amount: 800,
          categoryId: 2,
          title: 'سوبرماركت',
          date: DateTime(2026, 11, 10),
          createdAt: now,
          updatedAt: now,
        ),
        ExpenseModel(
          id: 4,
          amount: 400,
          categoryId: 1,
          title: 'مواصلات',
          date: DateTime(2026, 11, 12),
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final recurring = <RecurringExpenseModel>[
        RecurringExpenseModel(
          id: 1,
          title: 'إنترنت منزلي',
          amount: 250,
          categoryId: 3,
          frequency: RecurrenceFrequency.monthly,
          dayOfMonth: 25,
          nextDueDate: DateTime(2026, 12, 25),
          createdAt: now,
        ),
      ];

      final res = ExpenseReportAnalytics.compare(
        currentExpenses: currentExpenses,
        previousExpenses: prevExpenses,
        currentRange: currentRange,
        previousRange: prevRange,
        categoriesById: byId,
        totalIncome: 5000,
        recurringRules: recurring,
        now: now,
      );

      expect(res.currentTotal, 1500);
      expect(res.previousTotal, 1200);
      expect(res.deltaAmount, 300);
      expect(res.deltaPercent, closeTo(25.0, 0.01));
      expect(res.topIncreasedCategory?.category.id, 2);
      expect(res.topDecreasedCategory?.category.id, 1);
      expect(res.remainingDays, 16); // Dec 31 days - 15 elapsed
      expect(res.upcomingRecurringTotal, 250);
      // Pace: 1500 / 15 = 100/day * 16 remaining = 1600 -> 1500 + 1600 + 250 = 3350
      expect(res.projectedPeriodTotal, closeTo(3350.0, 0.01));
      expect(res.projectedRemainingBudget, closeTo(1650.0, 0.01));
    });
  });

  group('ExpenseReportExporter', () {
    test('builds UTF-8 BOM CSV and RTL HTML ignoring privacy mode masking', () {
      CurrencyFormatter.privacyMode = true;
      final now = DateTime(2026, 12, 15, 14, 5);
      final expenses = <ExpenseModel>[
        ExpenseModel(
          id: 1,
          amount: 420.5,
          categoryId: 2,
          title: 'سوبرماركت, طلبات',
          note: 'دفع بالكارت',
          calculationExpression: '200 + 220.5',
          date: now,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final byId = <int, CategoryModel>{
        for (final c in sampleCategories) c.id!: c,
      };
      final breakdown = <CategoryBreakdownItem>[
        CategoryBreakdownItem(
          category: sampleCategories[1],
          total: 420.5,
          percentage: 100,
          count: 1,
        ),
      ];
      final currentRange = DatePeriodRange(
        type: PeriodType.monthly,
        start: DateTime(2026, 12, 1),
        end: DateTime(2027, 1, 1),
      );
      final budget = BudgetCalculator.compute(
        totalIncome: 3000,
        totalSpent: 420.5,
        range: currentRange,
        now: now,
      );

      final csv = ExpenseReportExporter.buildCsv(
        periodLabel: 'ديسمبر 2026',
        currencySymbol: 'ج.م',
        expenses: expenses,
        categoriesById: byId,
        breakdown: breakdown,
        budget: budget,
      );
      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(csv, contains('420.50'));
      expect(csv, contains('"سوبرماركت, طلبات"'));
      expect(csv, isNot(contains('••••')));

      final html = ExpenseReportExporter.buildPrintableHtml(
        periodLabel: 'ديسمبر 2026',
        currencySymbol: 'ج.م',
        expenses: expenses,
        categoriesById: byId,
        breakdown: breakdown,
        budget: budget,
      );
      expect(html, contains('dir="rtl"'));
      expect(html, contains('تقرير المصروفات — مصاريفي'));
      expect(html, contains('420.5'));
      expect(html, isNot(contains('••••')));
    });
  });

  group('AutoBackupCoordinator', () {
    test('evaluates due schedule accurately across frequencies', () {
      final now = DateTime(2026, 12, 28, 12, 0);
      expect(
        AutoBackupCoordinator.isDue(
          enabled: false,
          frequency: AutoBackupFrequency.daily,
          lastBackupAt: null,
          now: now,
        ),
        isFalse,
      );
      expect(
        AutoBackupCoordinator.isDue(
          enabled: true,
          frequency: AutoBackupFrequency.daily,
          lastBackupAt: null,
          now: now,
        ),
        isTrue,
      );
      expect(
        AutoBackupCoordinator.isDue(
          enabled: true,
          frequency: AutoBackupFrequency.daily,
          lastBackupAt: now.subtract(const Duration(hours: 12)),
          now: now,
        ),
        isFalse,
      );
      expect(
        AutoBackupCoordinator.isDue(
          enabled: true,
          frequency: AutoBackupFrequency.every3Days,
          lastBackupAt: now.subtract(const Duration(days: 3)),
          now: now,
        ),
        isTrue,
      );
      expect(
        AutoBackupCoordinator.isDue(
          enabled: true,
          frequency: AutoBackupFrequency.weekly,
          lastBackupAt: now.subtract(const Duration(days: 6)),
          now: now,
        ),
        isFalse,
      );
    });

    test('hashes content ignoring volatile exportedAt field', () {
      final jsonA = jsonEncode(<String, dynamic>{
        'version': 5,
        'exportedAt': '2026-12-27T10:00:00.000',
        'expenses': <Map<String, dynamic>>[
          <String, dynamic>{'id': 1, 'amount': 50},
        ],
      });
      final jsonB = jsonEncode(<String, dynamic>{
        'exportedAt': '2026-12-28T22:00:00.000',
        'version': 5,
        'expenses': <Map<String, dynamic>>[
          <String, dynamic>{'amount': 50, 'id': 1},
        ],
      });
      final jsonC = jsonEncode(<String, dynamic>{
        'exportedAt': '2026-12-28T22:00:00.000',
        'version': 5,
        'expenses': <Map<String, dynamic>>[
          <String, dynamic>{'amount': 75, 'id': 1},
        ],
      });
      expect(
        AutoBackupCoordinator.computeContentHash(jsonA),
        AutoBackupCoordinator.computeContentHash(jsonB),
      );
      expect(
        AutoBackupCoordinator.computeContentHash(jsonA),
        isNot(AutoBackupCoordinator.computeContentHash(jsonC)),
      );
    });

    test('prunes only oldest automatic backups beyond retention limit and keeps manual backups', () {
      final base = DateTime(2026, 12, 28, 12, 0);
      final backups = <CloudBackupSnapshot>[
        for (var i = 0; i < 7; i++)
          CloudBackupSnapshot(
            id: 'auto_$i',
            uid: 'u1',
            label: 'نسخة تلقائية · يوم $i',
            version: 5,
            categoriesCount: 9,
            expensesCount: i,
            incomesCount: 1,
            payloadJson: '{}',
            createdAt: base.subtract(Duration(days: i)),
          ),
        CloudBackupSnapshot(
          id: 'manual_old',
          uid: 'u1',
          label: 'نسخة يدوية قديمة',
          version: 5,
          categoriesCount: 9,
          expensesCount: 20,
          incomesCount: 1,
          payloadJson: '{}',
          createdAt: base.subtract(const Duration(days: 60)),
        ),
      ];

      final toPrune = AutoBackupCoordinator.snapshotIdsToPrune(backups, keepCount: 5);
      expect(toPrune, <String>['auto_5', 'auto_6']);
      expect(toPrune.contains('manual_old'), isFalse);
    });
  });
}
