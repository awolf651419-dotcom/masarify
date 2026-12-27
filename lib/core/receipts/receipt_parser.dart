import 'package:masarify/core/utils/arabic_normalizer.dart';

/// Parsed fields extracted from raw OCR receipt text.
class ReceiptParseResult {
  const ReceiptParseResult({
    this.detectedAmount,
    this.detectedTitle,
    this.detectedDate,
    this.candidateAmounts = const <double>[],
    required this.rawText,
  });

  final double? detectedAmount;
  final String? detectedTitle;
  final DateTime? detectedDate;
  final List<double> candidateAmounts;
  final String rawText;
}

/// Pure-Dart heuristic parser for Arabic & English receipts scanned via OCR.
class ReceiptParser {
  ReceiptParser._();

  static const List<String> _totalKeywords = <String>[
    'الاجمالي',
    'الإجمالي',
    'اجمالي',
    'المجموع',
    'المطلوب',
    'الصافي',
    'المدفوع',
    'grand total',
    'amount due',
    'net total',
    'balance due',
    'to pay',
    'total',
  ];

  static const List<String> _ignoreTotalKeywords = <String>[
    'subtotal',
    'sub-total',
    'sub total',
    'المجموع الفرعي',
    'فرعي',
    'tax',
    'vat',
    'ضريب',
    'ضريبة',
    'discount',
    'خصم',
    'change',
    'الباقي',
    'cash',
    'نقدي',
  ];

  static const List<String> _boilerplateKeywords = <String>[
    'invoice',
    'receipt',
    'tax',
    'vat',
    'tel',
    'phone',
    'mobile',
    'date',
    'time',
    'welcome',
    'thank',
    'فاتوره',
    'فاتورة',
    'ايصال',
    'إيصال',
    'ضريبي',
    'تليفون',
    'هاتف',
    'موبايل',
    'التاريخ',
    'الوقت',
    'شكرا',
    'شكراً',
    'www.',
    'http',
  ];

  static final RegExp _dateYmdRegex =
      RegExp(r'(20\d{2})[-/\.](\d{1,2})[-/\.](\d{1,2})');
  static final RegExp _dateDmyRegex =
      RegExp(r'(\d{1,2})[-/\.](\d{1,2})[-/\.](20\d{2})');
  static final RegExp _numberRegex =
      RegExp(r'\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?');

  static ReceiptParseResult parse(String rawText) {
    final normalizedText = ArabicNormalizer.normalizeDigits(rawText)
        .replaceAll('٫', '.')
        .replaceAll('٬', ',')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');

    final lines = normalizedText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final detectedDate = _extractDate(lines);
    final detectedTitle = _extractMerchantTitle(lines);

    // Collect keyword-prioritized totals and general numeric candidates.
    final keywordAmounts = <double>[];
    final allAmounts = <double>{};

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineNorm = _normalizeForKeyword(line);
      final cleanedLine = _stripDatesAndPhones(line);
      final lineNums = _extractAmounts(cleanedLine);
      final hasDecimalInLine = lineNums.any((v) => v != v.truncateToDouble());

      for (final n in lineNums) {
        if (!_looksLikeBareYear(n, hasDecimalInLine)) {
          allAmounts.add(n);
        }
      }

      final isTotalLine = _containsAny(lineNorm, _totalKeywords) &&
          !_containsAny(lineNorm, _ignoreTotalKeywords);
      if (isTotalLine) {
        if (lineNums.isNotEmpty) {
          keywordAmounts.add(lineNums.last);
        } else if (i + 1 < lines.length) {
          final nextNums = _extractAmounts(_stripDatesAndPhones(lines[i + 1]));
          if (nextNums.isNotEmpty) {
            keywordAmounts.add(nextNums.first);
          }
        }
      }
    }

    final sortedCandidates = allAmounts.toList()
      ..sort((a, b) => b.compareTo(a));

    double? detectedAmount;
    if (keywordAmounts.isNotEmpty) {
      // If multiple total-like lines exist (e.g. total & grand total), prefer the largest.
      keywordAmounts.sort((a, b) => b.compareTo(a));
      detectedAmount = keywordAmounts.first;
      sortedCandidates.remove(detectedAmount);
      sortedCandidates.insert(0, detectedAmount);
    } else if (sortedCandidates.isNotEmpty) {
      detectedAmount = sortedCandidates.first;
    }

    return ReceiptParseResult(
      detectedAmount: detectedAmount,
      detectedTitle: detectedTitle,
      detectedDate: detectedDate,
      candidateAmounts: sortedCandidates.take(5).toList(growable: false),
      rawText: rawText,
    );
  }

  static String _normalizeForKeyword(String text) =>
      ArabicNormalizer.normalize(text).toLowerCase();

  static bool _containsAny(String haystack, List<String> needles) {
    for (final n in needles) {
      final normNeedle = _normalizeForKeyword(n);
      if (haystack.contains(normNeedle)) return true;
    }
    return false;
  }

  static String _stripDatesAndPhones(String line) {
    var out = line.replaceAll(_dateYmdRegex, ' ').replaceAll(_dateDmyRegex, ' ');
    // Strip phone numbers / barcodes (8+ contiguous digits).
    out = out.replaceAll(RegExp(r'\b\d{8,}\b'), ' ');
    // Strip time tokens like 14:35 or 09:05:12.
    out = out.replaceAll(RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b'), ' ');
    return out;
  }

  static List<double> _extractAmounts(String text) {
    final results = <double>[];
    for (final match in _numberRegex.allMatches(text)) {
      final raw = match.group(0)?.replaceAll(',', '');
      if (raw == null || raw.isEmpty) continue;
      // Skip integer-only long tokens (phones / receipt numbers).
      if (!raw.contains('.') && raw.length >= 7) continue;
      final val = double.tryParse(raw);
      if (val != null && val > 0 && val <= 10000000) {
        results.add(double.parse(val.toStringAsFixed(2)));
      }
    }
    return results;
  }

  static bool _looksLikeBareYear(double value, bool lineHasDecimal) {
    if (value != value.truncateToDouble()) return false;
    final intVal = value.toInt();
    return lineHasDecimal && intVal >= 1990 && intVal <= 2035;
  }

  static DateTime? _extractDate(List<String> lines) {
    for (final line in lines) {
      final ymd = _dateYmdRegex.firstMatch(line);
      if (ymd != null) {
        final y = int.tryParse(ymd.group(1)!);
        final m = int.tryParse(ymd.group(2)!);
        final d = int.tryParse(ymd.group(3)!);
        if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
          return DateTime(y, m, d);
        }
      }
      final dmy = _dateDmyRegex.firstMatch(line);
      if (dmy != null) {
        final d = int.tryParse(dmy.group(1)!);
        final m = int.tryParse(dmy.group(2)!);
        final y = int.tryParse(dmy.group(3)!);
        if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
          return DateTime(y, m, d);
        }
      }
    }
    return null;
  }

  static String? _extractMerchantTitle(List<String> lines) {
    for (final line in lines) {
      if (line.length < 3 || line.length > 48) continue;
      final norm = _normalizeForKeyword(line);
      if (_containsAny(norm, _boilerplateKeywords)) continue;
      if (_containsAny(norm, _totalKeywords)) continue;
      // Must contain at least two letters (Arabic or Latin) and not be mostly digits.
      final letters = RegExp(r'[a-zA-Z\u0621-\u064A]').allMatches(line).length;
      final digits = RegExp(r'\d').allMatches(line).length;
      if (letters >= 2 && letters > digits) {
        return line;
      }
    }
    return null;
  }
}
