import 'package:masarify/core/update/update_models.dart';
import 'package:material_ui/material_ui.dart';

/// User preferences persisted in SharedPreferences.
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.monthStartDay = 1,
    this.weekStartDay = DateTime.saturday,
    this.currencySymbol = 'ج.م',
    this.updateManifestUrl = kDefaultUpdateManifestUrl,
    this.autoCheckUpdates = true,
  });

  final ThemeMode themeMode;

  /// Day of month (1..31) on which the user's monthly expense cycle begins.
  final int monthStartDay;

  /// Weekday constant ([DateTime.saturday], [DateTime.sunday], [DateTime.monday]).
  final int weekStartDay;

  /// Currency label shown next to amounts (e.g. `ج.م`, `ر.س`, `$`).
  final String currencySymbol;

  /// URL of `version.json` or GitHub Releases API (`.../releases/latest`).
  final String updateManifestUrl;

  /// Whether to check silently for updates once on app startup.
  final bool autoCheckUpdates;

  AppSettings copyWith({
    ThemeMode? themeMode,
    int? monthStartDay,
    int? weekStartDay,
    String? currencySymbol,
    String? updateManifestUrl,
    bool? autoCheckUpdates,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      monthStartDay: (monthStartDay ?? this.monthStartDay).clamp(1, 31),
      weekStartDay: weekStartDay ?? this.weekStartDay,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      updateManifestUrl: updateManifestUrl ?? this.updateManifestUrl,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSettings &&
        other.themeMode == themeMode &&
        other.monthStartDay == monthStartDay &&
        other.weekStartDay == weekStartDay &&
        other.currencySymbol == currencySymbol &&
        other.updateManifestUrl == updateManifestUrl &&
        other.autoCheckUpdates == autoCheckUpdates;
  }

  @override
  int get hashCode => Object.hash(
        themeMode,
        monthStartDay,
        weekStartDay,
        currencySymbol,
        updateManifestUrl,
        autoCheckUpdates,
      );
}
