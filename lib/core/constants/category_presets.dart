import 'package:material_ui/material_ui.dart';

/// Definition for a default seeded expense category.
class CategorySeed {
  const CategorySeed({
    required this.name,
    required this.iconKey,
    required this.colorValue,
  });

  final String name;
  final String iconKey;
  final int colorValue;
}

/// Static icon and color catalogs used across the app.
///
/// Storing string [iconKey] values in SQLite and mapping them to compile-time
/// `const Icons.*` entries preserves Flutter release icon tree-shaking.
class CategoryPresets {
  CategoryPresets._();

  static const String fallbackIconKey = 'other';

  static const Map<String, IconData> iconCatalog = <String, IconData>{
    'bus': Icons.directions_bus_rounded,
    'food': Icons.restaurant_rounded,
    'wifi': Icons.wifi_rounded,
    'services': Icons.miscellaneous_services_rounded,
    'mom': Icons.volunteer_activism_rounded,
    'brother': Icons.person_rounded,
    'wallet': Icons.account_balance_wallet_rounded,
    'savings': Icons.savings_rounded,
    'other': Icons.category_rounded,
    'coffee': Icons.local_cafe_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'home': Icons.home_rounded,
    'health': Icons.medical_services_rounded,
    'car': Icons.directions_car_rounded,
    'phone': Icons.smartphone_rounded,
    'bolt': Icons.bolt_rounded,
    'gift': Icons.card_giftcard_rounded,
    'school': Icons.school_rounded,
    'clothes': Icons.checkroom_rounded,
    'fitness': Icons.fitness_center_rounded,
    'pets': Icons.pets_rounded,
    'travel': Icons.flight_rounded,
    'entertainment': Icons.movie_rounded,
    'repair': Icons.build_rounded,
    'books': Icons.menu_book_rounded,
    'charity': Icons.favorite_rounded,
    'work': Icons.work_rounded,
    'baby': Icons.child_care_rounded,
    'tech': Icons.devices_rounded,
    'bank': Icons.account_balance_rounded,
    'family': Icons.family_restroom_rounded,
    'group': Icons.groups_rounded,
    'investment': Icons.trending_up_rounded,
    'swap': Icons.swap_vert_rounded,
    'credit_card': Icons.credit_card_rounded,
    'more': Icons.more_horiz_rounded,
  };

  /// Ordered list of selectable icon keys for the category editor.
  static List<String> get iconKeys => iconCatalog.keys.toList(growable: false);

  /// Returns a compile-time constant [IconData] for the given [key].
  static IconData iconForKey(String key) {
    return iconCatalog[key] ?? Icons.category_rounded;
  }

  /// 16 curated ARGB32 colors with strong contrast on both light and dark UIs.
  static const List<int> colorCatalog = <int>[
    0xFF0D9488, // Emerald Teal
    0xFF2563EB, // Royal Blue
    0xFFEA580C, // Vivid Orange
    0xFF7C3AED, // Purple
    0xFF0891B2, // Cyan
    0xFFDB2777, // Pink
    0xFF4F46E5, // Indigo
    0xFFD97706, // Amber
    0xFF16A34A, // Green
    0xFF64748B, // Slate
    0xFFDC2626, // Red
    0xFF0284C7, // Sky
    0xFF9333EA, // Violet
    0xFF65A30D, // Lime
    0xFFCA8A04, // Gold
    0xFF475569, // Charcoal Slate
  ];

  /// Default categories seeded into SQLite on first launch.
  static const List<CategorySeed> defaultCategories = <CategorySeed>[
    CategorySeed(name: 'مواصلات', iconKey: 'bus', colorValue: 0xFF2563EB),
    CategorySeed(name: 'أكل', iconKey: 'food', colorValue: 0xFFEA580C),
    CategorySeed(name: 'باقة', iconKey: 'wifi', colorValue: 0xFF7C3AED),
    CategorySeed(name: 'خدمات', iconKey: 'services', colorValue: 0xFF0891B2),
    CategorySeed(name: 'أمي', iconKey: 'mom', colorValue: 0xFFDB2777),
    CategorySeed(name: 'أخي', iconKey: 'brother', colorValue: 0xFF4F46E5),
    CategorySeed(name: 'مصروف', iconKey: 'wallet', colorValue: 0xFFD97706),
    CategorySeed(name: 'حصالة', iconKey: 'savings', colorValue: 0xFF16A34A),
    CategorySeed(name: 'أخرى', iconKey: 'other', colorValue: 0xFF64748B),
  ];
}
