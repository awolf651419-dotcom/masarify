import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/export/balance_report_exporter.dart';
import 'package:masarify/core/security/app_lock_service.dart';
import 'package:masarify/core/utils/balance_analytics.dart';
import 'package:masarify/data/models/balance_models.dart';

void main() {
  group('AppLockService', () {
    test('generates unique salts, hashes deterministically, and verifies PIN strictly', () {
      final fake = FakeSecurityBridge(
        biometricsAvailable: true,
        authenticateResult: true,
      );
      final service = AppLockService(bridge: fake);

      final s1 = service.generateSalt();
      final s2 = service.generateSalt();
      expect(s1, isNotEmpty);
      expect(s2, isNotEmpty);
      expect(s1, isNot(s2));

      final hash = service.hashPin('2468', s1);
      expect(hash, isNot('2468'));
      expect(hash.length, 64); // SHA-256 hex digest

      expect(service.verifyPin('2468', hash: hash, salt: s1), isTrue);
      expect(service.verifyPin('1234', hash: hash, salt: s1), isFalse);
      expect(service.verifyPin('2468', hash: hash, salt: s2), isFalse);
      expect(service.verifyPin('', hash: hash, salt: s1), isFalse);
    });

    test('delegates biometric capability and auth to platform bridge', () async {
      final fake = FakeSecurityBridge(
        biometricsAvailable: true,
        authenticateResult: false,
      );
      final service = AppLockService(bridge: fake);

      expect(await service.canUseBiometrics(), isTrue);
      expect(await service.authenticateWithBiometrics(), isFalse);
      expect(fake.authenticateCalls, 1);

      fake.authenticateResult = true;
      expect(await service.authenticateWithBiometrics(), isTrue);
      expect(fake.authenticateCalls, 2);
    });
  });

  group('BalanceReportExporter', () {
    final accounts = <BalanceAccount>[
      const BalanceAccount(
        id: 1,
        name: 'حساب البنك الأهلي',
        kind: BalanceAccountKind.asset,
        iconKey: 'bank',
        colorValue: 0xFF16A34A,
      ),
      const BalanceAccount(
        id: 2,
        name: 'فيزا المشتريات',
        kind: BalanceAccountKind.creditCard,
        iconKey: 'credit_card',
        colorValue: 0xFFD97706,
        creditLimit: 50000,
        dueDay: 10,
      ),
    ];

    final snapshots = <DailyBalanceSnapshot>[
      DailyBalanceSnapshot(
        dateKey: '2026-12-01',
        date: DateTime(2026, 12, 1),
        note: 'بداية الشهر, راتب',
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
        entries: const <DailyBalanceEntry>[
          DailyBalanceEntry(
            accountId: 1,
            accountNameSnapshot: 'حساب البنك الأهلي',
            kindSnapshot: BalanceAccountKind.asset,
            amount: 20000,
          ),
          DailyBalanceEntry(
            accountId: 2,
            accountNameSnapshot: 'فيزا المشتريات',
            kindSnapshot: BalanceAccountKind.creditCard,
            amount: 45000,
            creditLimitSnapshot: 50000,
          ),
        ],
      ),
      DailyBalanceSnapshot(
        dateKey: '2026-12-02',
        date: DateTime(2026, 12, 2),
        createdAt: DateTime(2026, 12, 2),
        updatedAt: DateTime(2026, 12, 2),
        entries: const <DailyBalanceEntry>[
          DailyBalanceEntry(
            accountId: 1,
            accountNameSnapshot: 'حساب البنك الأهلي',
            kindSnapshot: BalanceAccountKind.asset,
            amount: 25000,
          ),
          DailyBalanceEntry(
            accountId: 2,
            accountNameSnapshot: 'فيزا المشتريات',
            kindSnapshot: BalanceAccountKind.creditCard,
            amount: 46000,
            creditLimitSnapshot: 50000,
          ),
        ],
      ),
    ];

    test('buildCsv outputs UTF-8 BOM, Arabic headers, escaped notes, and summary rows', () {
      final csv = BalanceReportExporter.buildCsv(
        accounts,
        snapshots,
        periodLabel: 'ديسمبر 2026',
        currencySymbol: 'ج.م',
      );
      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(csv, contains('حساب البنك الأهلي'));
      expect(csv, contains('الصافي النهائي'));
      expect(csv, contains('"بداية الشهر, راتب"'));
      expect(csv, contains('ملخص الفترة'));
      expect(csv, contains('عدد الأيام المسجلة,2'));
      expect(csv, contains('أول صافي مسجل,15000.00'));
      expect(csv, contains('آخر صافي مسجل,21000.00'));
      expect(csv, contains('التغير في الفترة,6000.00'));
    });

    test('buildPrintableHtml outputs RTL Arabic HTML with KPIs and obligations table', () {
      final series = BalanceAnalytics.buildDailySeries(
        snapshots,
        metric: BalanceChartMetric.finalNet,
      );
      final insights = BalanceAnalytics.computeInsights(
        series,
        snapshots,
        now: DateTime(2026, 12, 2),
      );
      final obligations = BalanceAnalytics.computeUpcomingObligations(
        accounts,
        snapshots.last,
        now: DateTime(2026, 12, 2),
      );

      final html = BalanceReportExporter.buildPrintableHtml(
        accounts,
        snapshots,
        periodLabel: 'ديسمبر 2026',
        currencySymbol: 'ج.م',
        insights: insights,
        obligations: obligations,
      );

      expect(html, contains('dir="rtl"'));
      expect(html, contains('تقرير الرصيد اليومي — مصاريفي'));
      expect(html, contains('حساب البنك الأهلي'));
      expect(html, contains('الالتزامات ومواعيد السداد القادمة'));
      expect(html, contains('السيولة المتوقعة بعد سداد المستحقات'));
    });
  });
}
