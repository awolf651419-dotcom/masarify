import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';

void main() {
  group('ArabicNormalizer', () {
    test('normalizes alef variants, taa marbuta, and alef maksura', () {
      expect(ArabicNormalizer.matches('أكل', 'اكل'), isTrue);
      expect(ArabicNormalizer.matches('أمي', 'امي'), isTrue);
      expect(ArabicNormalizer.matches('أخي', 'اخي'), isTrue);
      expect(ArabicNormalizer.matches('باقة', 'باقه'), isTrue);
      expect(ArabicNormalizer.matches('حصالة', 'حصاله'), isTrue);
      expect(ArabicNormalizer.matches('أخرى', 'اخري'), isTrue);
      expect(ArabicNormalizer.matches('إيجار', 'ايجار'), isTrue);
      expect(ArabicNormalizer.matches('آيس كريم', 'ايس'), isTrue);
    });

    test('ignores Arabic diacritics and tatweel', () {
      expect(ArabicNormalizer.matches('مُوَاصَلَات', 'مواصلات'), isTrue);
      expect(ArabicNormalizer.matches('مـصـروف', 'مصروف'), isTrue);
    });

    test('normalizes Arabic-Indic digits for numeric search', () {
      expect(ArabicNormalizer.normalizeDigits('١٢٥٠.٥'), '1250.5');
      expect(ArabicNormalizer.matches('150 ج.م', '١٥٠'), isTrue);
    });
  });
}
