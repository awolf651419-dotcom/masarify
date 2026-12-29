import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:masarify/data/models/category_model.dart';

/// Structured transaction extracted from an Egyptian bank/wallet notification or SMS.
class ParsedBankNotification {
  const ParsedBankNotification({
    required this.fingerprint,
    required this.packageName,
    required this.sourceLabel,
    required this.rawTitle,
    required this.rawBody,
    required this.kind,
    required this.amount,
    this.remainingBalance,
    required this.merchantName,
    required this.suggestedTitle,
    required this.receivedAt,
  });

  final String fingerprint;
  final String packageName;
  final String sourceLabel;
  final String rawTitle;
  final String rawBody;
  final CapturedTransactionKind kind;
  final double amount;
  final double? remainingBalance;
  final String merchantName;
  final String suggestedTitle;
  final DateTime receivedAt;

  CapturedNotificationModel toModel({
    int? suggestedCategoryId,
    required DateTime createdAt,
  }) {
    return CapturedNotificationModel(
      fingerprint: fingerprint,
      packageName: packageName,
      sourceLabel: sourceLabel,
      rawTitle: rawTitle,
      rawBody: rawBody,
      kind: kind,
      amount: amount,
      remainingBalance: remainingBalance,
      merchantName: merchantName,
      suggestedTitle: suggestedTitle,
      suggestedCategoryId: suggestedCategoryId,
      receivedAt: receivedAt,
      status: CapturedNotificationStatus.pending,
      createdAt: createdAt,
    );
  }
}

/// Local, offline parser for Egyptian bank, InstaPay, Vodafone Cash, Orange Cash,
/// Etisalat Cash, WE Pay, Fawry, and credit-card notifications / SMS messages.
class BankNotificationParser {
  BankNotificationParser._();

  static const List<String> _otpKeywords = <String>[
    'otp',
    'one-time',
    'one time password',
    'verification code',
    'security code',
    'passcode',
    'كود التحقق',
    'رمز التحقق',
    'الرقم السري المتغير',
    'رمز التاكيد',
    'كود التاكيد',
    'كلمة المرور لمرة واحدة',
  ];

  static const List<String> _creditKeywords = <String>[
    'تم ايداع',
    'ايداع',
    'تم استلام',
    'استلام',
    'استلمت',
    'تم اضافه',
    'اضافه مبلغ',
    'تحويل وارد',
    'حول لك',
    'تم تحويل اليك',
    'تحويل الي حسابك',
    'استرداد',
    'كاش باك',
    'credited',
    'credit of',
    'deposited',
    'deposit of',
    'received',
    'incoming transfer',
    'refund',
    'cashback',
    'added to your',
  ];

  static const List<String> _debitKeywords = <String>[
    'تم خصم',
    'خصم مبلغ',
    'خصم',
    'تم دفع',
    'دفع',
    'سداد',
    'شراء',
    'عمليه شراء',
    'سحب',
    'تم سحب',
    'تم تحويل مبلغ',
    'تم تحويل',
    'حولت',
    'تحويل الي',
    'تحويل لرقم',
    'تحويل لـ',
    'دفعت',
    'debited',
    'debit of',
    'purchase',
    'purchased',
    'paid',
    'payment of',
    'spent',
    'withdrawn',
    'withdrawal',
    'transferred to',
    'sent to',
    'you sent',
    'sent egp',
    'charged',
  ];

  static const List<String> _balanceHints = <String>[
    'الرصيد المتاح',
    'الرصيد الحالي',
    'الرصيد الكلي',
    'رصيدك الحالي',
    'رصيدك المتاح',
    'رصيدك الان',
    'رصيدك هو',
    'رصيدك',
    'الرصيد',
    'المتبقي',
    'available balance',
    'avail bal',
    'avail. bal',
    'available limit',
    'curr bal',
    'current balance',
    'new balance',
    'balance is',
    'balance:',
    'bal:',
    'bal ',
    'limit is',
  ];

  static const List<({String label, List<String> hints})> _knownSources =
      <({String label, List<String> hints})>[
    (
      label: 'إنستاباي',
      hints: <String>['instapay', 'انستاباي', 'انستا باي', 'com.egyptianbanks.instapay'],
    ),
    (
      label: 'فودافون كاش',
      hints: <String>['vodafone cash', 'vf-cash', 'vfcash', 'فودافون كاش', 'فودافون'],
    ),
    (
      label: 'اتصالات كاش',
      hints: <String>['etisalat cash', 'e& cash', 'اتصالات كاش', 'اتصالات'],
    ),
    (
      label: 'أورنج كاش',
      hints: <String>['orange cash', 'اورنج كاش', 'اورانج كاش', 'أورنج'],
    ),
    (
      label: 'وي باي',
      hints: <String>['we pay', 'wepay', 'وي باي', 'telecom egypt'],
    ),
    (
      label: 'البنك الأهلي',
      hints: <String>['nbe', 'alahly', 'al ahly', 'البنك الاهلي', 'الاهلي المصري', 'ahly'],
    ),
    (
      label: 'بنك مصر',
      hints: <String>['banquemisr', 'banque misr', 'bm ', 'بنك مصر'],
    ),
    (
      label: 'بنك القاهرة',
      hints: <String>['banque du caire', 'bdc', 'بنك القاهره'],
    ),
    (
      label: 'CIB',
      hints: <String>['cib', 'commercial international bank', 'التجاري الدولي'],
    ),
    (
      label: 'QNB',
      hints: <String>['qnb', 'قطر الوطني'],
    ),
    (
      label: 'بنك الإسكندرية',
      hints: <String>['alexbank', 'bank of alexandria', 'بنك الاسكندريه'],
    ),
    (
      label: 'فوري',
      hints: <String>['fawry', 'فوري', 'myfawry'],
    ),
    (
      label: 'فاليو',
      hints: <String>['valu', 'فاليو'],
    ),
    (
      label: 'تيلدا',
      hints: <String>['telda', 'تيلدا'],
    ),
    (
      label: 'HSBC',
      hints: <String>['hsbc'],
    ),
    (
      label: 'البنك العربي الأفريقي',
      hints: <String>['aaib', 'العربي الافريقي'],
    ),
  ];

  static final RegExp _currencyNumberPattern = RegExp(
    r'(?:(egp|le|l\.e\.?|usd|eur|sar|aed|ج\.?\s*م\.?|جنيه(?:ا|اً|ات)?(?:\s*مصري)?)\s*(\d+(?:,\d{3})*(?:\.\d{1,2})?))|(?:(\d+(?:,\d{3})*(?:\.\d{1,2})?)\s*(egp|le|l\.e\.?|usd|eur|sar|aed|ج\.?\s*م\.?|جنيه(?:ا|اً|ات)?(?:\s*مصري)?))',
    caseSensitive: false,
  );

  static final RegExp _balanceRegex = RegExp(
    r'(?:الرصيد(?:\s*(?:المتاح|الحالي|الكلي|المتبقي))?|رصيدك(?:\s*(?:الحالي|المتاح|الان|هو))?|available\s+(?:balance|limit)|avail\.?\s*bal\.?|current\s+balance|new\s+balance|balance|bal\.?)\s*[:=\-]?\s*(?:is|هو)?\s*(?:egp|le|l\.e\.?|usd|eur|sar|aed|ج\.?\s*م\.?|جنيه(?:ا|اً|ات)?)?\s*(\d+(?:,\d{3})*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _phonePattern = RegExp(r'\b01[0125]\d{8}\b');
  static final RegExp _datePattern =
      RegExp(r'\b\d{1,4}[/\-]\d{1,2}[/\-]\d{1,4}\b');
  static final RegExp _timePattern = RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b');
  static final RegExp _cardMaskPattern =
      RegExp(r'(?:[*xX]{2,}\s*\d{2,4}|\bending(?:\s+in|\s+with)?\s+\d{4}\b|(?:بطاق[ةه]|كارت|card)\s*(?:رقم|no\.?|#)?\s*\d{4}\b)', caseSensitive: false);

  static String _normalizeForMatch(String input) {
    final digitsNormalized = ArabicNormalizer.normalizeDigits(input)
        .replaceAll('٫', '.')
        .replaceAll('٬', ',')
        .replaceAll('\u061C', '')
        .replaceAll('\u200F', '')
        .replaceAll('\u200E', '');
    return ArabicNormalizer.normalize(digitsNormalized);
  }

  static String _normalizeDigitsAndPunctuation(String input) {
    return ArabicNormalizer.normalizeDigits(input)
        .replaceAll('٫', '.')
        .replaceAll('٬', ',')
        .replaceAll('\u061C', '')
        .replaceAll('\u200F', '')
        .replaceAll('\u200E', '')
        .trim();
  }

  static ParsedBankNotification? parse({
    required String title,
    required String body,
    String packageName = '',
    String appLabel = '',
    DateTime? receivedAt,
  }) {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    final combinedRaw = '$cleanTitle $cleanBody'.trim();
    if (combinedRaw.isEmpty) return null;

    final normalizedFull = _normalizeForMatch(combinedRaw);
    final sanitizedText = _normalizeDigitsAndPunctuation(combinedRaw);

    final hasOtpWord = _otpKeywords.any(normalizedFull.contains);
    final kind = _detectKind(normalizedFull);
    if (hasOtpWord && kind == null) return null;

    // Require an explicit financial action verb/keyword so random messages
    // containing "100 جنيه" aren't falsely captured as bank transactions.
    if (kind == null) return null;

    final remainingBalance = _extractRemainingBalance(sanitizedText);
    final amount = _extractTransactionAmount(
      sanitizedText,
      normalizedFull,
      remainingBalance: remainingBalance,
    );
    if (amount == null || amount <= 0) return null;

    // Drop pure OTP messages even if they mention a number alongside a generic word.
    if (hasOtpWord &&
        !_currencyNumberPattern.hasMatch(sanitizedText)) {
      return null;
    }

    final timestamp = receivedAt ?? DateTime.now();
    final sourceLabel = _detectSourceLabel(
      packageName: packageName,
      appLabel: appLabel,
      title: cleanTitle,
      normalizedFull: normalizedFull,
    );
    final merchantName = _extractMerchantName(sanitizedText, sourceLabel);
    final suggestedTitle = _buildSuggestedTitle(
      kind: kind,
      sourceLabel: sourceLabel,
      merchantName: merchantName,
    );

    final fingerprint = computeFingerprint(
      packageName: packageName,
      sourceLabel: sourceLabel,
      amount: amount,
      kind: kind,
      receivedAt: timestamp,
      rawBody: sanitizedText,
    );

    return ParsedBankNotification(
      fingerprint: fingerprint,
      packageName: packageName.trim(),
      sourceLabel: sourceLabel,
      rawTitle: cleanTitle,
      rawBody: cleanBody.isNotEmpty ? cleanBody : cleanTitle,
      kind: kind,
      amount: amount,
      remainingBalance: remainingBalance,
      merchantName: merchantName,
      suggestedTitle: suggestedTitle,
      receivedAt: timestamp,
    );
  }

  static CapturedTransactionKind? _detectKind(String normalized) {
    // Handle explicit Arabic credit phrasing before debit checks because
    // "تم تحويل مبلغ 500 جنيه إليك" contains "تم تحويل" (otherwise debit).
    const strongCredit = <String>[
      'تم استلام',
      'استلام مبلغ',
      'استلمت',
      'تم تحويل اليك',
      'حول لك',
      'تحويل وارد',
      'تحويل الي حسابك',
      'تم ايداع',
      'ايداع مبلغ',
      'تم اضافه',
      'استرداد',
      'كاش باك',
      'incoming transfer',
      'received',
      'credited',
      'deposited',
      'refund',
      'cashback',
      'added to your',
    ];
    for (final phrase in strongCredit) {
      if (normalized.contains(phrase)) {
        return CapturedTransactionKind.income;
      }
    }

    // Specific credit phrase: "تم تحويل ... إليك / لحسابك / لمحفظتك / من رقم ..."
    if ((normalized.contains('تحويل') || normalized.contains('transfer')) &&
        (normalized.contains('اليك') ||
            normalized.contains('الي حسابك') ||
            normalized.contains('لحسابك') ||
            normalized.contains('لمحفظتك') ||
            (normalized.contains('من رقم') &&
                !normalized.contains('لرقم') &&
                !normalized.contains('الي رقم')))) {
      return CapturedTransactionKind.income;
    }

    for (final phrase in _debitKeywords) {
      if (normalized.contains(phrase)) {
        return CapturedTransactionKind.expense;
      }
    }

    for (final phrase in _creditKeywords) {
      if (normalized.contains(phrase)) {
        return CapturedTransactionKind.income;
      }
    }

    return null;
  }

  static double? _extractRemainingBalance(String text) {
    final normalizedArabic = ArabicNormalizer.normalize(text)
        .replaceAll('٫', '.')
        .replaceAll('٬', ',');
    final match = _balanceRegex.firstMatch(normalizedArabic);
    if (match == null) return null;
    final raw = match.group(1)?.replaceAll(',', '');
    final value = raw == null ? null : double.tryParse(raw);
    if (value == null || value < 0) return null;
    return value;
  }

  static double? _extractTransactionAmount(
    String sanitizedText,
    String normalizedFull, {
    double? remainingBalance,
  }) {
    // 1. Prefer amounts paired with explicit currency markers outside balance clauses.
    final candidates = <({double value, int start, bool nearBalance, bool nearAction})>[];
    final normalizedArabic = ArabicNormalizer.normalize(sanitizedText)
        .replaceAll('٫', '.')
        .replaceAll('٬', ',');

    for (final m in _currencyNumberPattern.allMatches(normalizedArabic)) {
      final numStr = (m.group(2) ?? m.group(3) ?? '').replaceAll(',', '');
      final val = double.tryParse(numStr);
      if (val == null || val <= 0 || val > 50000000) continue;
      if (_isInsideRange(m.start, m.end, normalizedArabic, _phonePattern)) continue;
      if (_isInsideRange(m.start, m.end, normalizedArabic, _datePattern)) continue;
      if (_isInsideRange(m.start, m.end, normalizedArabic, _timePattern)) continue;
      if (_isInsideRange(m.start, m.end, normalizedArabic, _cardMaskPattern)) continue;

      final lookbackStart = (m.start - 30).clamp(0, normalizedArabic.length);
      final before = normalizedArabic.substring(lookbackStart, m.start);
      final nearBalance = _balanceHints.any(before.contains);
      final nearAction = _debitKeywords.any(before.contains) ||
          _creditKeywords.any(before.contains);

      candidates.add((
        value: val,
        start: m.start,
        nearBalance: nearBalance,
        nearAction: nearAction,
      ));
    }

    if (candidates.isNotEmpty) {
      final nonBalance = candidates.where((c) => !c.nearBalance).toList();
      final pool = nonBalance.isNotEmpty ? nonBalance : candidates;
      final actionMatch = pool.where((c) => c.nearAction).toList();
      if (actionMatch.isNotEmpty) return actionMatch.first.value;
      return pool.first.value;
    }

    // 2. Fallback: look for number right after a transaction verb, avoiding balance/phone/card/date.
    final actionVerbRegex = RegExp(
      r'(?:تم خصم|خصم|تم دفع|دفع|سداد|شراء|سحب|تم تحويل|حولت|تم استلام|استلمت|تم ايداع|ايداع|مبلغ|amount|debited|credited|paid|spent|purchase(?:d)?|sent|received|withdrawn|deposited)\s*(?:مبلغ|of|for|:)?\s*(\d+(?:,\d{3})*(?:\.\d{1,2})?)',
      caseSensitive: false,
    );
    final verbMatch = actionVerbRegex.firstMatch(normalizedArabic);
    if (verbMatch != null) {
      final val = double.tryParse((verbMatch.group(1) ?? '').replaceAll(',', ''));
      if (val != null && val > 0 && val <= 50000000) {
        if (remainingBalance == null || (val - remainingBalance).abs() > 0.001) {
          return val;
        }
      }
    }

    return null;
  }

  static bool _isInsideRange(int start, int end, String text, RegExp pattern) {
    for (final m in pattern.allMatches(text)) {
      if (start >= m.start && end <= m.end) return true;
    }
    return false;
  }

  static String _detectSourceLabel({
    required String packageName,
    required String appLabel,
    required String title,
    required String normalizedFull,
  }) {
    final hay = _normalizeForMatch('$packageName $appLabel $title $normalizedFull');
    for (final source in _knownSources) {
      if (source.hints.any((hint) => hay.contains(_normalizeForMatch(hint)))) {
        return source.label;
      }
    }
    final trimmedApp = appLabel.trim();
    if (trimmedApp.isNotEmpty &&
        !trimmedApp.toLowerCase().contains('messages') &&
        trimmedApp != 'الرسائل') {
      return trimmedApp;
    }
    final trimmedTitle = title.trim();
    if (trimmedTitle.isNotEmpty && trimmedTitle.length <= 28) {
      return trimmedTitle;
    }
    return 'إشعار بنكي';
  }

  static String _extractMerchantName(String sanitizedText, String sourceLabel) {
    final patterns = <RegExp>[
      RegExp(
        r'(?:لدى|لدي|عند|في متجر|من متجر)\s+([^\n.,،;:|]{2,45})',
      ),
      RegExp(
        r'(?:لرقم|إلى رقم|الي رقم|إلى|الي|لـ|لصالح)\s+([^\n.,،;:|]{2,45})',
      ),
      RegExp(
        r'\b(?:at|to|from)\s+([A-Za-z0-9\u0600-\u06FF &._\-\+]{2,40})',
        caseSensitive: false,
      ),
    ];

    for (final pattern in patterns) {
      final m = pattern.firstMatch(sanitizedText);
      if (m == null) continue;
      var raw = (m.group(1) ?? '').trim();
      // Cut off trailing clauses such as "الرصيد", "بتاريخ", "on 12/12", "avail", "card".
      raw = raw.split(
        RegExp(
          r'\s+(?:الرصيد|رصيدك|رصيد|بتاريخ|يوم|في\s+\d|من\s+بطاقة|باستخدام|عبر|on\s+\d|at\s+\d|avail|available|bal|balance|card|ending|ref|with|via|by)\b',
          caseSensitive: false,
        ),
      ).first.trim();
      raw = raw.replaceAll(RegExp(r'[\.\-:,،]+$'), '').trim();
      if (raw.isEmpty) continue;
      final normRaw = _normalizeForMatch(raw);
      if (normRaw == 'حسابك' ||
          normRaw == 'بطاقتك' ||
          normRaw == 'محفظتك' ||
          normRaw == 'your account' ||
          normRaw == 'your card' ||
          normRaw == 'your wallet') {
        continue;
      }
      if (raw.toLowerCase() == sourceLabel.toLowerCase()) continue;
      return raw.length > 40 ? raw.substring(0, 40).trim() : raw;
    }

    return '';
  }

  static String _buildSuggestedTitle({
    required CapturedTransactionKind kind,
    required String sourceLabel,
    required String merchantName,
  }) {
    if (merchantName.isNotEmpty) {
      return kind == CapturedTransactionKind.income
          ? 'تحويل وارد من $merchantName'
          : merchantName;
    }
    return kind == CapturedTransactionKind.income
        ? 'إيداع / استلام ($sourceLabel)'
        : 'عملية ($sourceLabel)';
  }

  static String computeFingerprint({
    required String packageName,
    required String sourceLabel,
    required double amount,
    required CapturedTransactionKind kind,
    required DateTime receivedAt,
    required String rawBody,
  }) {
    final minuteBucket = receivedAt.millisecondsSinceEpoch ~/ 60000;
    final bodyNorm = _normalizeForMatch(rawBody);
    final bodyPrefix = bodyNorm.length > 80 ? bodyNorm.substring(0, 80) : bodyNorm;
    final raw =
        '${packageName.trim().toLowerCase()}|$sourceLabel|${amount.toStringAsFixed(2)}|${kind.key}|$minuteBucket|$bodyPrefix';
    return sha256.convert(utf8.encode(raw)).toString().substring(0, 24);
  }

  /// Suggests a best-matching active category ID based on Egyptian merchant and
  /// notification text keywords.
  static int? suggestCategoryId(
    ParsedBankNotification parsed,
    List<CategoryModel> activeCategories,
  ) {
    if (activeCategories.isEmpty) return null;
    final text = _normalizeForMatch(
      '${parsed.merchantName} ${parsed.suggestedTitle} ${parsed.rawBody}',
    );

    const rules = <({List<String> catNames, List<String> keywords})>[
      (
        catNames: <String>['أكل', 'طعام', 'مطاعم'],
        keywords: <String>[
          'carrefour', 'كارفور', 'kazyon', 'كازيون', 'bim', 'بيم', 'spinneys',
          'سبينيس', 'talabat', 'طلبات', 'elmenus', 'المنيوز', 'mcdonald', 'ماك',
          'kfc', 'كنتاكي', 'starbucks', 'ستاربكس', 'قهوه', 'مطعم', 'سوبرماركت',
          'سوبر ماركت', 'مخبز', 'هايبر', 'hyper', 'breadfast', 'بريدفاست',
          'seoudi', 'سعودي', 'fathalla', 'فتح الله', 'cafe', 'restaurant',
          'food', 'bakery', 'grocery',
        ],
      ),
      (
        catNames: <String>['مواصلات', 'نقل', 'بنزين'],
        keywords: <String>[
          'uber', 'اوبر', 'careem', 'كريم', 'indrive', 'اندرايف', 'didi', 'ديدي',
          'swvl', 'سويفل', 'بنزين', 'وقود', 'total', 'توتال', 'mobil', 'موبيل',
          'chillout', 'تشيل اوت', 'wataniya', 'وطنيه', 'shell', 'شل', 'مترو',
          'قطار', 'مواقف', 'parking', 'fuel', 'gas', 'transport',
        ],
      ),
      (
        catNames: <String>['باقة', 'انترنت', 'موبايل', 'اتصالات'],
        keywords: <String>[
          'شحن', 'باقه', 'انترنت', 'نت', 'تجديد', 'فاتوره موبايل', 'we internet',
          'telecom egypt', 'المصريه للاتصالات', 'vodafone bill', 'orange',
          'etisalat', 'mobile', 'internet', 'data', 'recharge', 'airtime',
        ],
      ),
      (
        catNames: <String>['خدمات', 'فواتير'],
        keywords: <String>[
          'fawry', 'فوري', 'كهرباء', 'مياه', 'غاز', 'petrotrade', 'بتروتريد',
          'تاون جاس', 'towngas', 'نادي', 'صيدليه', 'عزبي', 'سيف', 'pharmacy',
          'hospital', 'مستشفي', 'دكتور', 'طبي', 'bill', 'utility', 'service',
          'netflix', 'spotify', 'youtube', 'google', 'apple', 'amazon', 'امازون',
          'noon', 'نون', 'jumia', 'جوميا',
        ],
      ),
      (
        catNames: <String>['حصالة', 'ادخار', 'تحويل'],
        keywords: <String>['حصاله', 'ادخار', 'ثندر', 'thndr', 'استثمار'],
      ),
    ];

    for (final rule in rules) {
      final matchedKeyword =
          rule.keywords.any((kw) => text.contains(_normalizeForMatch(kw)));
      if (!matchedKeyword) continue;
      for (final cat in activeCategories) {
        final normCat = _normalizeForMatch(cat.name);
        if (rule.catNames.any((n) => normCat.contains(_normalizeForMatch(n)))) {
          return cat.id;
        }
      }
    }

    // Fallback to "أخرى" if present, otherwise first active category.
    for (final cat in activeCategories) {
      if (_normalizeForMatch(cat.name) == _normalizeForMatch('أخرى')) {
        return cat.id;
      }
    }
    return activeCategories.first.id;
  }
}
