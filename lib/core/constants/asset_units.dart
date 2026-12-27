/// Metadata describing a supported account currency or gold karat unit.
class AssetUnitInfo {
  const AssetUnitInfo({
    required this.code,
    required this.labelAr,
    required this.shortUnit,
    required this.defaultRate,
    this.isGold = false,
  });

  final String code;
  final String labelAr;
  final String shortUnit;
  final double defaultRate;
  final bool isGold;
}

/// Registry of supported base, foreign currency, and gold units for the Daily
/// Balance Tracker, with conversion rate resolution helpers.
class AssetUnits {
  AssetUnits._();

  static const String baseCode = 'BASE';

  static const List<AssetUnitInfo> all = <AssetUnitInfo>[
    AssetUnitInfo(
      code: baseCode,
      labelAr: 'عملة التطبيق',
      shortUnit: '',
      defaultRate: 1.0,
    ),
    AssetUnitInfo(
      code: 'USD',
      labelAr: 'دولار أمريكي (\$)',
      shortUnit: '\$',
      defaultRate: 50.0,
    ),
    AssetUnitInfo(
      code: 'EUR',
      labelAr: 'يورو (€)',
      shortUnit: '€',
      defaultRate: 54.0,
    ),
    AssetUnitInfo(
      code: 'SAR',
      labelAr: 'ريال سعودي',
      shortUnit: 'ر.س',
      defaultRate: 13.3,
    ),
    AssetUnitInfo(
      code: 'AED',
      labelAr: 'درهم إماراتي',
      shortUnit: 'د.إ',
      defaultRate: 13.6,
    ),
    AssetUnitInfo(
      code: 'GOLD_21',
      labelAr: 'ذهب عيار 21 (جرام)',
      shortUnit: 'جم 21',
      defaultRate: 3800.0,
      isGold: true,
    ),
    AssetUnitInfo(
      code: 'GOLD_24',
      labelAr: 'ذهب عيار 24 (جرام)',
      shortUnit: 'جم 24',
      defaultRate: 4340.0,
      isGold: true,
    ),
    AssetUnitInfo(
      code: 'GOLD_18',
      labelAr: 'ذهب عيار 18 (جرام)',
      shortUnit: 'جم 18',
      defaultRate: 3255.0,
      isGold: true,
    ),
  ];

  static List<AssetUnitInfo> get convertible =>
      all.where((u) => u.code != baseCode).toList(growable: false);

  static AssetUnitInfo byCode(String? code) {
    final normalized = (code ?? baseCode).trim().toUpperCase();
    for (final unit in all) {
      if (unit.code == normalized) return unit;
    }
    return all.first;
  }

  static bool isForeignOrGold(String? code) {
    final normalized = (code ?? baseCode).trim().toUpperCase();
    return normalized.isNotEmpty && normalized != baseCode;
  }

  /// Resolves the unit-to-base conversion rate:
  /// 1. `BASE` always returns `1.0`.
  /// 2. Positive global rate from [globalRates].
  /// 3. Positive account-level [fallbackRate] (when not `1.0` unless set deliberately).
  /// 4. Preset [AssetUnitInfo.defaultRate].
  static double effectiveRate(
    String? unitCode,
    Map<String, double> globalRates, {
    double fallbackRate = 1.0,
  }) {
    final info = byCode(unitCode);
    if (info.code == baseCode) return 1.0;

    final globalVal = globalRates[info.code];
    if (globalVal != null && globalVal > 0) return globalVal;

    if (fallbackRate > 0 && (fallbackRate - 1.0).abs() > 0.0001) {
      return fallbackRate;
    }
    return info.defaultRate;
  }
}
