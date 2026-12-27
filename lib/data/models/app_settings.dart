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
    this.fontScale = 1.0,
    this.familyRole = 'father',
    this.userDisplayName = '',
    this.activeFamilyId = '',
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

  /// Global app text scale multiplier (`0.85`..`1.35`).
  final double fontScale;

  /// Family role key (`'father'`, `'wife'`, `'child'`).
  final String familyRole;

  /// Display name shown inside the family group.
  final String userDisplayName;

  /// Active Firestore family group ID (empty when not joined).
  final String activeFamilyId;

  AppSettings copyWith({
    ThemeMode? themeMode,
    int? monthStartDay,
    int? weekStartDay,
    String? currencySymbol,
    String? updateManifestUrl,
    bool? autoCheckUpdates,
    double? fontScale,
    String? familyRole,
    String? userDisplayName,
    String? activeFamilyId,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      monthStartDay: (monthStartDay ?? this.monthStartDay).clamp(1, 31),
      weekStartDay: weekStartDay ?? this.weekStartDay,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      updateManifestUrl: updateManifestUrl ?? this.updateManifestUrl,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
      fontScale: (fontScale ?? this.fontScale).clamp(0.85, 1.35),
      familyRole: familyRole ?? this.familyRole,
      userDisplayName: userDisplayName ?? this.userDisplayName,
      activeFamilyId: activeFamilyId ?? this.activeFamilyId,
    );
  }

  Map<String, dynamic> toBackupJson() => <String, dynamic>{
        'monthStartDay': monthStartDay,
        'weekStartDay': weekStartDay,
        'currencySymbol': currencySymbol,
        'fontScale': fontScale,
        'familyRole': familyRole,
        'userDisplayName': userDisplayName,
      };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSettings &&
        other.themeMode == themeMode &&
        other.monthStartDay == monthStartDay &&
        other.weekStartDay == weekStartDay &&
        other.currencySymbol == currencySymbol &&
        other.updateManifestUrl == updateManifestUrl &&
        other.autoCheckUpdates == autoCheckUpdates &&
        other.fontScale == fontScale &&
        other.familyRole == familyRole &&
        other.userDisplayName == userDisplayName &&
        other.activeFamilyId == activeFamilyId;
  }

  @override
  int get hashCode => Object.hash(
        themeMode,
        monthStartDay,
        weekStartDay,
        currencySymbol,
        updateManifestUrl,
        autoCheckUpdates,
        fontScale,
        familyRole,
        userDisplayName,
        activeFamilyId,
      );
}
