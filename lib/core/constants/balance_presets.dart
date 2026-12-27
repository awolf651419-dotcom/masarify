import 'package:masarify/data/models/balance_models.dart';

/// Definition for a default seeded daily balance account.
class BalanceAccountSeed {
  const BalanceAccountSeed({
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    this.creditLimit = 0.0,
    this.autoSyncFamilyAllowance = false,
  });

  final String name;
  final BalanceAccountKind kind;
  final String iconKey;
  final int colorValue;
  final double creditLimit;
  final bool autoSyncFamilyAllowance;
}

/// Default Egyptian personal finance accounts seeded into SQLite v3+.
class BalancePresets {
  BalancePresets._();

  static const List<BalanceAccountSeed> defaultAccounts = <BalanceAccountSeed>[
    BalanceAccountSeed(
      name: 'حساب البنك الأهلي',
      kind: BalanceAccountKind.asset,
      iconKey: 'bank',
      colorValue: 0xFF16A34A,
    ),
    BalanceAccountSeed(
      name: 'حساب بنك القاهرة',
      kind: BalanceAccountKind.asset,
      iconKey: 'bank',
      colorValue: 0xFFEA580C,
    ),
    BalanceAccountSeed(
      name: 'فودافون كاش',
      kind: BalanceAccountKind.asset,
      iconKey: 'phone',
      colorValue: 0xFFDC2626,
    ),
    BalanceAccountSeed(
      name: 'الكاش في المحفظة (فلوس ورقية)',
      kind: BalanceAccountKind.asset,
      iconKey: 'wallet',
      colorValue: 0xFF0D9488,
    ),
    BalanceAccountSeed(
      name: 'المصروف المتبقي للزوجة والأولاد',
      kind: BalanceAccountKind.asset,
      iconKey: 'family',
      colorValue: 0xFFDB2777,
      autoSyncFamilyAllowance: true,
    ),
    BalanceAccountSeed(
      name: 'رصيد جمعية',
      kind: BalanceAccountKind.asset,
      iconKey: 'group',
      colorValue: 0xFF7C3AED,
    ),
    BalanceAccountSeed(
      name: 'رصيد شقة العاشر',
      kind: BalanceAccountKind.asset,
      iconKey: 'home',
      colorValue: 0xFF2563EB,
    ),
    BalanceAccountSeed(
      name: 'رصيد الحصالة',
      kind: BalanceAccountKind.asset,
      iconKey: 'savings',
      colorValue: 0xFF65A30D,
    ),
    BalanceAccountSeed(
      name: 'استثمار ثندر',
      kind: BalanceAccountKind.asset,
      iconKey: 'investment',
      colorValue: 0xFF4F46E5,
    ),
    BalanceAccountSeed(
      name: 'رصيد النقطة',
      kind: BalanceAccountKind.signedAsset,
      iconKey: 'swap',
      colorValue: 0xFF0891B2,
    ),
    BalanceAccountSeed(
      name: 'فيزا المشتريات (المتاح للشراء)',
      kind: BalanceAccountKind.creditCard,
      iconKey: 'credit_card',
      colorValue: 0xFFD97706,
      creditLimit: 0.0,
    ),
  ];
}
