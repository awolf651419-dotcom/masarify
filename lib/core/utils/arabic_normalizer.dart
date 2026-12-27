/// Normalizes Arabic text and Arabic-Indic digits for forgiving search matching.
class ArabicNormalizer {
  ArabicNormalizer._();

  static final RegExp _diacriticsAndTatweel =
      RegExp(r'[\u064B-\u065F\u0670\u0640]');
  static final RegExp _alefVariants = RegExp(r'[أإآٱ]');
  static final RegExp _whitespace = RegExp(r'\s+');

  /// Converts Arabic-Indic (`٠-٩`) and Extended Arabic-Indic (`۰-۹`) digits
  /// to Western ASCII digits (`0-9`).
  static String normalizeDigits(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        buffer.writeCharCode(0x30 + (rune - 0x0660));
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buffer.writeCharCode(0x30 + (rune - 0x06F0));
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// Normalizes [input] by trimming, lowercasing, removing tashkeel/tatweel,
  /// unifying alef/taa marbuta/alef maksura forms, and normalizing digits.
  static String normalize(String input) {
    if (input.isEmpty) return '';
    var text = normalizeDigits(input).trim().toLowerCase();
    text = text.replaceAll(_diacriticsAndTatweel, '');
    text = text.replaceAll(_alefVariants, 'ا');
    text = text.replaceAll('ة', 'ه');
    text = text.replaceAll('ى', 'ي');
    text = text.replaceAll('ؤ', 'و');
    text = text.replaceAll('ئ', 'ي');
    text = text.replaceAll(_whitespace, ' ');
    return text;
  }

  /// Returns `true` if normalized [haystack] contains normalized [needle].
  static bool matches(String haystack, String needle) {
    final normalizedNeedle = normalize(needle);
    if (normalizedNeedle.isEmpty) return true;
    return normalize(haystack).contains(normalizedNeedle);
  }
}
