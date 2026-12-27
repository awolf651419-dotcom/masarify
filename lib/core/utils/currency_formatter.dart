import 'package:intl/intl.dart';

/// Formats currency values with Western digits (`0-9`) and clean decimals.
class CurrencyFormatter {
  CurrencyFormatter._();

  static final NumberFormat _wholeFormat = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _decimalFormat = NumberFormat('#,##0.00', 'en_US');

  /// When enabled, formatted monetary displays are masked (`••••`) for privacy.
  static bool privacyMode = false;

  /// Formats [amount] with thousands separators (e.g. `1,250 ج.م` or `1,250.50 ج.م`).
  static String format(
    double amount, {
    String symbol = 'ج.م',
    bool respectPrivacy = true,
  }) {
    final trimmed = symbol.trim();
    if (respectPrivacy && privacyMode) {
      return trimmed.isEmpty ? '••••' : '•••• $trimmed';
    }
    final numberPart = formatNumber(amount, respectPrivacy: false);
    if (trimmed.isEmpty) return numberPart;
    return '$numberPart $trimmed';
  }

  /// Formats only the numeric part using Western digits.
  static String formatNumber(double amount, {bool respectPrivacy = true}) {
    if (respectPrivacy && privacyMode) return '••••';
    final rounded = double.parse(amount.toStringAsFixed(2));
    if (rounded == 0) return '0';
    if (rounded == rounded.truncateToDouble()) {
      return _wholeFormat.format(rounded.toInt());
    }
    return _decimalFormat.format(rounded);
  }

  /// Compact chart axis label (e.g. `1.5k` -> `1.5ك`).
  static String formatCompact(double amount, {bool respectPrivacy = true}) {
    if (respectPrivacy && privacyMode) return '•••';
    final abs = amount.abs();
    if (abs >= 1000000) {
      final v = (amount / 1000000).toStringAsFixed(1).replaceFirst('.0', '');
      return '$vم';
    }
    if (abs >= 1000) {
      final v = (amount / 1000).toStringAsFixed(1).replaceFirst('.0', '');
      return '$vك';
    }
    return formatNumber(amount, respectPrivacy: false);
  }
}
