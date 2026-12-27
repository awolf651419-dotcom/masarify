import 'package:masarify/core/utils/balance_analytics.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/balance_models.dart';

/// Pure-Dart generator for Excel-friendly UTF-8 CSV and printable Arabic RTL
/// HTML/PDF reports of Daily Balance snapshots.
class BalanceReportExporter {
  BalanceReportExporter._();

  static String _csvEscape(String value) {
    final needsQuotes = value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  static String _htmlEscape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static String buildCsv(
    List<BalanceAccount> accounts,
    List<DailyBalanceSnapshot> snapshots, {
    required String periodLabel,
    required String currencySymbol,
  }) {
    final activeAccounts = accounts.where((a) => !a.isArchived).toList();
    final sorted = List<DailyBalanceSnapshot>.from(snapshots)
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));

    final buffer = StringBuffer()..write('\uFEFF'); // UTF-8 BOM for Excel Arabic support
    buffer.writeln('تقرير الرصيد اليومي - مصاريفي,${_csvEscape(periodLabel)},العملة: ${_csvEscape(currencySymbol)}');

    final headers = <String>[
      'التاريخ',
      ...activeAccounts.map((a) => a.name),
      'مديونية فيزا المشتريات',
      'المجموع بدون الفيزا',
      'الصافي النهائي',
      'ملاحظات',
    ];
    buffer.writeln(headers.map(_csvEscape).join(','));

    for (final snap in sorted) {
      final row = <String>[
        snap.dateKey,
        ...activeAccounts.map((a) {
          final id = a.id;
          final val = id == null ? 0.0 : snap.valueForAccount(id);
          return val.toStringAsFixed(2);
        }),
        snap.totalCreditCardDebt.toStringAsFixed(2),
        snap.totalWithoutCreditCard.toStringAsFixed(2),
        snap.finalNetTotal.toStringAsFixed(2),
        snap.note ?? '',
      ];
      buffer.writeln(row.map(_csvEscape).join(','));
    }

    if (sorted.isNotEmpty) {
      final latest = sorted.last;
      final first = sorted.first;
      final change = latest.finalNetTotal - first.finalNetTotal;
      final avg = sorted.fold<double>(0.0, (s, x) => s + x.finalNetTotal) /
          sorted.length;
      buffer.writeln();
      buffer.writeln('ملخص الفترة');
      buffer.writeln('عدد الأيام المسجلة,${sorted.length}');
      buffer.writeln('أول صافي مسجل,${first.finalNetTotal.toStringAsFixed(2)}');
      buffer.writeln('آخر صافي مسجل,${latest.finalNetTotal.toStringAsFixed(2)}');
      buffer.writeln('التغير في الفترة,${change.toStringAsFixed(2)}');
      buffer.writeln('المتوسط اليومي,${avg.toStringAsFixed(2)}');
    }

    return buffer.toString();
  }

  static String buildPrintableHtml(
    List<BalanceAccount> accounts,
    List<DailyBalanceSnapshot> snapshots, {
    required String periodLabel,
    required String currencySymbol,
    required BalancePeriodInsights insights,
    required ObligationsForecast obligations,
  }) {
    final activeAccounts = accounts.where((a) => !a.isArchived).toList();
    final sorted = List<DailyBalanceSnapshot>.from(snapshots)
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    final safePeriod = _htmlEscape(periodLabel);
    final safeCurrency = _htmlEscape(currencySymbol);

    final tableHeaderCells = <String>[
      '<th>التاريخ</th>',
      ...activeAccounts.map((a) => '<th>${_htmlEscape(a.name)}</th>'),
      '<th>مديونية الفيزا</th>',
      '<th>بدون الفيزا</th>',
      '<th>الصافي النهائي</th>',
    ].join();

    final rowsHtml = sorted.map((snap) {
      final cells = <String>[
        '<td dir="ltr">${_htmlEscape(snap.dateKey)}</td>',
        ...activeAccounts.map((a) {
          final val = a.id == null ? 0.0 : snap.valueForAccount(a.id!);
          return '<td dir="ltr">${_htmlEscape(CurrencyFormatter.formatNumber(val, respectPrivacy: false))}</td>';
        }),
        '<td dir="ltr" class="debt">${_htmlEscape(CurrencyFormatter.formatNumber(snap.totalCreditCardDebt, respectPrivacy: false))}</td>',
        '<td dir="ltr">${_htmlEscape(CurrencyFormatter.formatNumber(snap.totalWithoutCreditCard, respectPrivacy: false))}</td>',
        '<td dir="ltr" class="net">${_htmlEscape(CurrencyFormatter.formatNumber(snap.finalNetTotal, respectPrivacy: false))}</td>',
      ].join();
      return '<tr>$cells</tr>';
    }).join();

    final obligationsHtml = obligations.obligations.isEmpty
        ? ''
        : '''
<h2>الالتزامات ومواعيد السداد القادمة</h2>
<table>
  <thead>
    <tr><th>الحساب</th><th>موعد السداد</th><th>المتبقي</th><th>المبلغ المتوقع</th></tr>
  </thead>
  <tbody>
    ${obligations.obligations.map((o) => '<tr><td>${_htmlEscape(o.accountName)}</td><td dir="ltr">${_htmlEscape(DailyBalanceSnapshot.formatDateKey(o.nextDueDate))}</td><td>${o.daysUntilDue} يوم</td><td dir="ltr">${_htmlEscape(CurrencyFormatter.format(o.amountDue, symbol: currencySymbol, respectPrivacy: false))}</td></tr>').join()}
  </tbody>
</table>
<p><strong>السيولة المتوقعة بعد سداد المستحقات:</strong> <span dir="ltr">${_htmlEscape(CurrencyFormatter.format(obligations.projectedLiquidityAfterDues, symbol: currencySymbol, respectPrivacy: false))}</span></p>
''';

    return '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8">
  <title>تقرير الرصيد اليومي - $safePeriod</title>
  <style>
    body { font-family: Arial, sans-serif; margin: 20px; color: #0f172a; direction: rtl; }
    h1 { color: #0d9488; margin-bottom: 4px; font-size: 22px; }
    h2 { color: #0f766e; font-size: 16px; margin-top: 22px; }
    .meta { color: #64748b; font-size: 13px; margin-bottom: 16px; }
    .kpis { display: flex; flex-wrap: wrap; gap: 10px; margin-bottom: 18px; }
    .kpi { border: 1px solid #cbd5e1; border-radius: 10px; padding: 10px 14px; min-width: 130px; }
    .kpi-label { font-size: 12px; color: #64748b; }
    .kpi-val { font-size: 16px; font-weight: bold; color: #0f172a; margin-top: 4px; }
    table { width: 100%; border-collapse: collapse; font-size: 11px; margin-top: 8px; }
    th, td { border: 1px solid #cbd5e1; padding: 6px; text-align: center; }
    th { background: #0d9488; color: white; }
    tr:nth-child(even) { background: #f8fafc; }
    .net { font-weight: bold; color: #0f766e; }
    .debt { color: #dc2626; }
  </style>
</head>
<body>
  <h1>تقرير الرصيد اليومي — مصاريفي</h1>
  <div class="meta">الفترة: $safePeriod · العملة: $safeCurrency · تاريخ الإنشاء: ${_htmlEscape(DatePeriodCalculator.formatShortDate(DateTime.now()))}</div>
  <div class="kpis">
    <div class="kpi"><div class="kpi-label">عدد الأيام المسجلة</div><div class="kpi-val">${insights.recordedDays}</div></div>
    <div class="kpi"><div class="kpi-label">آخر صافي مسجل</div><div class="kpi-val" dir="ltr">${_htmlEscape(CurrencyFormatter.format(insights.latestValue, symbol: currencySymbol, respectPrivacy: false))}</div></div>
    <div class="kpi"><div class="kpi-label">التغير في الفترة</div><div class="kpi-val" dir="ltr">${_htmlEscape(CurrencyFormatter.format(insights.periodChange, symbol: currencySymbol, respectPrivacy: false))}</div></div>
    <div class="kpi"><div class="kpi-label">المتوسط اليومي</div><div class="kpi-val" dir="ltr">${_htmlEscape(CurrencyFormatter.format(insights.averageValue, symbol: currencySymbol, respectPrivacy: false))}</div></div>
  </div>
  <h2>تفاصيل الأرصدة اليومية</h2>
  <table>
    <thead><tr>$tableHeaderCells</tr></thead>
    <tbody>$rowsHtml</tbody>
  </table>
  $obligationsHtml
</body>
</html>''';
  }
}
