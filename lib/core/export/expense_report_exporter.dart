import 'package:masarify/core/utils/budget_calculator.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/core/utils/expense_report_analytics.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/state/expenses_provider.dart';

/// Pure-Dart generator for Excel-friendly UTF-8 CSV and printable Arabic RTL
/// HTML/PDF reports of expenses, budgets, and period comparisons.
class ExpenseReportExporter {
  ExpenseReportExporter._();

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

  static String _formatDeltaPct(double? pct) {
    if (pct == null) return 'جديد';
    final sign = pct > 0 ? '+' : '';
    return '$sign${pct.toStringAsFixed(1)}%';
  }

  static String buildCsv({
    required String periodLabel,
    required String currencySymbol,
    required List<ExpenseModel> expenses,
    required Map<int, CategoryModel> categoriesById,
    required List<CategoryBreakdownItem> breakdown,
    BudgetSummary? budget,
    PeriodComparisonResult? comparison,
  }) {
    final total = expenses.fold<double>(0.0, (sum, e) => sum + e.amount);
    final sortedExpenses = List<ExpenseModel>.from(expenses)
      ..sort((a, b) => a.date.compareTo(b.date));

    final buffer = StringBuffer()..write('\uFEFF');
    buffer.writeln(
      'تقرير المصروفات - مصاريفي,${_csvEscape(periodLabel)},العملة: ${_csvEscape(currencySymbol)}',
    );
    buffer.writeln();
    buffer.writeln('ملخص الفترة');
    buffer.writeln('إجمالي المصروفات,${total.toStringAsFixed(2)}');
    buffer.writeln('عدد العمليات,${expenses.length}');

    if (budget != null && budget.hasBudget) {
      buffer.writeln(
        'إجمالي الدخل والميزانية,${budget.totalIncome.toStringAsFixed(2)}',
      );
      buffer.writeln(
        'المتبقي من الميزانية,${budget.remainingBalance.toStringAsFixed(2)}',
      );
      buffer.writeln(
        'نسبة الصرف,${budget.spentPercentage.toStringAsFixed(1)}%',
      );
      buffer.writeln(
        'حالة وتيرة الصرف,${_csvEscape(budget.paceStatus.labelAr)}',
      );
    }

    if (comparison != null) {
      buffer.writeln();
      buffer.writeln(
        'مقارنة مع الفترة السابقة (${_csvEscape(comparison.previousPeriodLabel)})',
      );
      buffer.writeln(
        'مصروفات الفترة السابقة,${comparison.previousTotal.toStringAsFixed(2)}',
      );
      buffer.writeln('الفرق,${comparison.deltaAmount.toStringAsFixed(2)}');
      buffer.writeln(
        'نسبة التغير,${_csvEscape(_formatDeltaPct(comparison.deltaPercent))}',
      );
      if (comparison.projectedPeriodTotal != null) {
        buffer.writeln(
          'التوقع بنهاية الفترة,${comparison.projectedPeriodTotal!.toStringAsFixed(2)}',
        );
      }
    }

    buffer.writeln();
    buffer.writeln('توزيع الأقسام');
    buffer.writeln('القسم,الإجمالي,عدد العمليات,النسبة %,الميزانية الشهرية');
    for (final item in breakdown) {
      buffer.writeln(
        <String>[
          _csvEscape(item.category.name),
          item.total.toStringAsFixed(2),
          '${item.count}',
          '${item.percentage.toStringAsFixed(1)}%',
          item.category.monthlyBudget > 0
              ? item.category.monthlyBudget.toStringAsFixed(2)
              : '0.00',
        ].join(','),
      );
    }

    buffer.writeln();
    buffer.writeln('تفاصيل العمليات');
    buffer.writeln('التاريخ,الوقت,القسم,الوصف,المبلغ,المعادلة,الملاحظات');
    for (final e in sortedExpenses) {
      final catName = categoriesById[e.categoryId]?.name ?? 'غير مصنف';
      final dateStr =
          '${e.date.year}-${e.date.month.toString().padLeft(2, '0')}-${e.date.day.toString().padLeft(2, '0')}';
      final timeStr =
          '${e.date.hour.toString().padLeft(2, '0')}:${e.date.minute.toString().padLeft(2, '0')}';
      buffer.writeln(
        <String>[
          dateStr,
          timeStr,
          _csvEscape(catName),
          _csvEscape(e.title.isNotEmpty ? e.title : catName),
          e.amount.toStringAsFixed(2),
          _csvEscape(e.calculationExpression ?? ''),
          _csvEscape(e.note ?? ''),
        ].join(','),
      );
    }

    return buffer.toString();
  }

  static String buildPrintableHtml({
    required String periodLabel,
    required String currencySymbol,
    required List<ExpenseModel> expenses,
    required Map<int, CategoryModel> categoriesById,
    required List<CategoryBreakdownItem> breakdown,
    BudgetSummary? budget,
    PeriodComparisonResult? comparison,
  }) {
    final total = expenses.fold<double>(0.0, (sum, e) => sum + e.amount);
    final sortedExpenses = List<ExpenseModel>.from(expenses)
      ..sort((a, b) => b.date.compareTo(a.date));
    final safePeriod = _htmlEscape(periodLabel);
    final safeCurrency = _htmlEscape(currencySymbol);

    final fmtTotal = _htmlEscape(
      CurrencyFormatter.format(total, symbol: currencySymbol, respectPrivacy: false),
    );
    final avgPerTx = expenses.isEmpty ? 0.0 : total / expenses.length;
    final fmtAvgTx = _htmlEscape(
      CurrencyFormatter.format(
        avgPerTx,
        symbol: currencySymbol,
        respectPrivacy: false,
      ),
    );

    final budgetHtml = (budget != null && budget.hasBudget)
        ? '''
  <section class="card">
    <h2>ملخص الميزانية ووتيرة الصرف</h2>
    <div class="grid">
      <div class="kpi"><span class="label">إجمالي الدخل</span><strong dir="ltr">${_htmlEscape(CurrencyFormatter.format(budget.totalIncome, symbol: currencySymbol, respectPrivacy: false))}</strong></div>
      <div class="kpi"><span class="label">المتبقي</span><strong dir="ltr" class="${budget.isOverBudget ? 'neg' : 'pos'}">${_htmlEscape(CurrencyFormatter.format(budget.remainingBalance, symbol: currencySymbol, respectPrivacy: false))}</strong></div>
      <div class="kpi"><span class="label">نسبة الصرف</span><strong>${budget.spentPercentage.toStringAsFixed(0)}% / ${budget.daysElapsedPercentage.toStringAsFixed(0)}% أيام</strong></div>
      <div class="kpi"><span class="label">الحالة</span><strong>${_htmlEscape(budget.paceStatus.labelAr)}</strong></div>
    </div>
  </section>'''
        : '';

    final comparisonHtml = comparison != null
        ? '''
  <section class="card">
    <h2>مقارنة مع الفترة السابقة (${_htmlEscape(comparison.previousPeriodLabel)})</h2>
    <div class="grid">
      <div class="kpi"><span class="label">الفترة السابقة</span><strong dir="ltr">${_htmlEscape(CurrencyFormatter.format(comparison.previousTotal, symbol: currencySymbol, respectPrivacy: false))}</strong></div>
      <div class="kpi"><span class="label">الفرق</span><strong dir="ltr" class="${comparison.deltaAmount > 0 ? 'neg' : 'pos'}">${_htmlEscape(CurrencyFormatter.format(comparison.deltaAmount, symbol: currencySymbol, respectPrivacy: false))} (${_htmlEscape(_formatDeltaPct(comparison.deltaPercent))})</strong></div>
      ${comparison.projectedPeriodTotal != null ? '<div class="kpi"><span class="label">التوقع بنهاية الفترة</span><strong dir="ltr">${_htmlEscape(CurrencyFormatter.format(comparison.projectedPeriodTotal!, symbol: currencySymbol, respectPrivacy: false))}</strong></div>' : ''}
    </div>
  </section>'''
        : '';

    final catRows = breakdown.map((item) {
      final budgetStr = item.category.monthlyBudget > 0
          ? _htmlEscape(
              CurrencyFormatter.format(
                item.category.monthlyBudget,
                symbol: currencySymbol,
                respectPrivacy: false,
              ),
            )
          : '—';
      return '''
      <tr>
        <td>${_htmlEscape(item.category.name)}</td>
        <td dir="ltr">${_htmlEscape(CurrencyFormatter.formatNumber(item.total, respectPrivacy: false))} $safeCurrency</td>
        <td>${item.count}</td>
        <td dir="ltr">${item.percentage.toStringAsFixed(1)}%</td>
        <td dir="ltr">$budgetStr</td>
      </tr>''';
    }).join();

    final expRows = sortedExpenses.map((e) {
      final catName = _htmlEscape(categoriesById[e.categoryId]?.name ?? 'غير مصنف');
      final title = _htmlEscape(e.title.isNotEmpty ? e.title : (categoriesById[e.categoryId]?.name ?? 'مصروف'));
      final note = _htmlEscape(e.note ?? '');
      final expr = _htmlEscape(e.calculationExpression ?? '');
      final dateStr = _htmlEscape(DatePeriodCalculator.formatShortDate(e.date));
      final amountStr = _htmlEscape(
        CurrencyFormatter.formatNumber(e.amount, respectPrivacy: false),
      );
      return '''
      <tr>
        <td>$dateStr</td>
        <td>$catName</td>
        <td>$title${expr.isNotEmpty ? '<div class="sub">$expr</div>' : ''}</td>
        <td dir="ltr" class="amt">$amountStr $safeCurrency</td>
        <td>$note</td>
      </tr>''';
    }).join();

    return '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8" />
  <title>تقرير المصروفات - $safePeriod</title>
  <style>
    * { box-sizing: border-box; }
    body {
      font-family: "Cairo", "Segoe UI", Tahoma, Arial, sans-serif;
      color: #0f172a;
      background: #ffffff;
      margin: 20px;
      line-height: 1.5;
    }
    header {
      border-bottom: 3px solid #0d9488;
      padding-bottom: 12px;
      margin-bottom: 18px;
      display: flex;
      justify-content: space-between;
      align-items: baseline;
    }
    header h1 { margin: 0; font-size: 22px; color: #0f766e; }
    header span { font-size: 13px; color: #475569; }
    .card {
      border: 1px solid #e2e8f0;
      border-radius: 10px;
      padding: 12px 14px;
      margin-bottom: 16px;
      background: #f8fafc;
    }
    h2 { margin: 0 0 10px; font-size: 15px; color: #1e293b; }
    .grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(140px, 1fr));
      gap: 10px;
    }
    .kpi {
      background: #ffffff;
      border: 1px solid #e2e8f0;
      border-radius: 8px;
      padding: 10px;
    }
    .kpi .label { display: block; font-size: 11px; color: #64748b; }
    .kpi strong { font-size: 15px; color: #0f172a; }
    .pos { color: #15803d !important; }
    .neg { color: #dc2626 !important; }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-bottom: 18px;
      font-size: 12px;
    }
    th, td {
      border: 1px solid #cbd5e1;
      padding: 7px 8px;
      text-align: right;
      vertical-align: top;
    }
    th { background: #0f766e; color: #ffffff; font-weight: 700; }
    tr:nth-child(even) td { background: #f8fafc; }
    .amt { font-weight: 700; white-space: nowrap; }
    .sub { font-size: 10px; color: #64748b; direction: ltr; text-align: right; }
    @media print {
      body { margin: 10px; }
      .card { break-inside: avoid; }
      thead { display: table-header-group; }
    }
  </style>
</head>
<body>
  <header>
    <h1>تقرير المصروفات — مصاريفي</h1>
    <span>الفترة: $safePeriod · العملة: $safeCurrency</span>
  </header>

  <section class="card">
    <div class="grid">
      <div class="kpi"><span class="label">إجمالي المصروفات</span><strong dir="ltr">$fmtTotal</strong></div>
      <div class="kpi"><span class="label">عدد العمليات</span><strong>${expenses.length}</strong></div>
      <div class="kpi"><span class="label">متوسط العملية</span><strong dir="ltr">$fmtAvgTx</strong></div>
    </div>
  </section>

  $budgetHtml
  $comparisonHtml

  <h2>توزيع الأقسام</h2>
  <table>
    <thead>
      <tr>
        <th>القسم</th>
        <th>الإجمالي</th>
        <th>عدد العمليات</th>
        <th>النسبة</th>
        <th>الميزانية</th>
      </tr>
    </thead>
    <tbody>
      ${catRows.isEmpty ? '<tr><td colspan="5">لا توجد مصروفات في هذه الفترة</td></tr>' : catRows}
    </tbody>
  </table>

  <h2>سجل العمليات التفصيلي</h2>
  <table>
    <thead>
      <tr>
        <th>التاريخ</th>
        <th>القسم</th>
        <th>الوصف</th>
        <th>المبلغ</th>
        <th>ملاحظات</th>
      </tr>
    </thead>
    <tbody>
      ${expRows.isEmpty ? '<tr><td colspan="5">لا توجد مصروفات مسجلة</td></tr>' : expRows}
    </tbody>
  </table>
</body>
</html>''';
  }
}
