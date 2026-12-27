import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/constants/category_presets.dart';

/// Expense category persisted in SQLite.
///
/// Uses [iconKey] mapped to compile-time `const Icons.*` entries in
/// [CategoryPresets] to keep Flutter release icon tree-shaking intact.
class CategoryModel {
  const CategoryModel({
    this.id,
    required this.name,
    required this.iconKey,
    required this.colorValue,
    this.isDefault = false,
    this.isArchived = false,
    this.sortOrder = 0,
  });

  final int? id;
  final String name;
  final String iconKey;
  final int colorValue;
  final bool isDefault;
  final bool isArchived;
  final int sortOrder;

  IconData get icon => CategoryPresets.iconForKey(iconKey);
  Color get color => Color(colorValue);

  CategoryModel copyWith({
    int? id,
    String? name,
    String? iconKey,
    int? colorValue,
    bool? isDefault,
    bool? isArchived,
    int? sortOrder,
  }) {
    return CategoryModel(
      id: id ?? this.id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      isDefault: isDefault ?? this.isDefault,
      isArchived: isArchived ?? this.isArchived,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) {
    return <String, Object?>{
      if (includeId && id != null) 'id': id,
      'name': name,
      'icon_key': iconKey,
      'color_value': colorValue,
      'is_default': isDefault ? 1 : 0,
      'is_archived': isArchived ? 1 : 0,
      'sort_order': sortOrder,
    };
  }

  factory CategoryModel.fromMap(Map<String, Object?> map) {
    return CategoryModel(
      id: map['id'] as int?,
      name: (map['name'] as String?) ?? '',
      iconKey: (map['icon_key'] as String?) ?? CategoryPresets.fallbackIconKey,
      colorValue: (map['color_value'] as int?) ?? 0xFF64748B,
      isDefault: ((map['is_default'] as int?) ?? 0) == 1,
      isArchived: ((map['is_archived'] as int?) ?? 0) == 1,
      sortOrder: (map['sort_order'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'iconKey': iconKey,
        'colorValue': colorValue,
        'isDefault': isDefault,
        'isArchived': isArchived,
        'sortOrder': sortOrder,
      };

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'] as int?,
      name: (json['name'] as String?) ?? '',
      iconKey: (json['iconKey'] as String?) ?? CategoryPresets.fallbackIconKey,
      colorValue: (json['colorValue'] as int?) ?? 0xFF64748B,
      isDefault: (json['isDefault'] as bool?) ?? false,
      isArchived: (json['isArchived'] as bool?) ?? false,
      sortOrder: (json['sortOrder'] as int?) ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CategoryModel &&
        other.id == id &&
        other.name == name &&
        other.iconKey == iconKey &&
        other.colorValue == colorValue &&
        other.isDefault == isDefault &&
        other.isArchived == isArchived &&
        other.sortOrder == sortOrder;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, iconKey, colorValue, isDefault, isArchived, sortOrder);
}
