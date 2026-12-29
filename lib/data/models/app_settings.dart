import 'package:flutter/foundation.dart' show mapEquals;
import 'package:masarify/core/update/update_models.dart';
import 'package:material_ui/material_ui.dart';

/// Schedule interval for automatic Google Cloud backups.
enum AutoBackupFrequency {
  daily('daily', 'يومياً', Duration(hours: 24)),
  every3Days('every_3_days', 'كل 3 أيام', Duration(days: 3)),
  weekly('weekly', 'أسبوعياً', Duration(days: 7));

  const AutoBackupFrequency(this.key, this.labelAr, this.interval);

  final String key;
  final String labelAr;
  final Duration interval;

  static AutoBackupFrequency fromKey(String? key) {
    return AutoBackupFrequency.values.firstWhere(
      (f) => f.key == key,
      orElse: () => AutoBackupFrequency.daily,
    );
  }
}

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
    this.appLockEnabled = false,
    this.appLockBiometricEnabled = false,
    this.appLockPinHash = '',
    this.appLockPinSalt = '',
    this.appLockTimeoutSeconds = 0,
    this.dailyBalanceReminderEnabled = false,
    this.dailyBalanceReminderHour = 21,
    this.dailyBalanceReminderMinute = 0,
    this.privacyModeEnabled = false,
    this.assetRates = const <String, double>{},
    this.autoCloudBackupEnabled = false,
    this.autoCloudBackupFrequency = 'daily',
    this.lastAutoCloudBackupAtMs,
    this.lastAutoCloudBackupHash = '',
    this.bankNotificationCaptureEnabled = false,
  });

  final ThemeMode themeMode;

  /// Day of month (1..31) on which the user's monthly expense cycle begins.
  final int monthStartDay;

  /// Weekday constant ([DateTime.saturday], [DateTime.sunday], [DateTime.monday]).
  final int weekStartDay;

  /// Currency label shown next to amounts (e.g. `ج.م`, `ر.س`, `$`).
  final String currencySymbol;

  /// Internal OTA manifest URL (hidden from user-facing UI).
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

  /// Whether PIN/biometric app lock is active on this device.
  final bool appLockEnabled;

  /// Whether fingerprint/biometric unlock is enabled alongside the PIN.
  final bool appLockBiometricEnabled;

  /// Salted SHA-256 hash of the user's PIN (never exported in backups).
  final String appLockPinHash;

  /// Random salt paired with [appLockPinHash] (never exported in backups).
  final String appLockPinSalt;

  /// Seconds in background before re-locking (`0` = immediate).
  final int appLockTimeoutSeconds;

  /// Whether the daily balance recording reminder is enabled.
  final bool dailyBalanceReminderEnabled;

  /// Hour (0..23) of the daily balance reminder.
  final int dailyBalanceReminderHour;

  /// Minute (0..59) of the daily balance reminder.
  final int dailyBalanceReminderMinute;

  /// Whether monetary values are masked across the UI (`••••`).
  final bool privacyModeEnabled;

  /// User-configured conversion rates for foreign currencies and gold karats.
  final Map<String, double> assetRates;

  /// Whether automatic silent Google Cloud backups are enabled when signed in.
  final bool autoCloudBackupEnabled;

  /// Frequency key (`'daily'`, `'every_3_days'`, `'weekly'`).
  final String autoCloudBackupFrequency;

  /// Timestamp (ms since epoch) of the last successful automatic cloud backup on this device.
  final int? lastAutoCloudBackupAtMs;

  /// Content hash (SHA-256 excluding `exportedAt`) of the last auto-backed-up payload.
  final String lastAutoCloudBackupHash;

  /// Whether local bank/wallet notification capture is enabled on this device.
  final bool bankNotificationCaptureEnabled;

  bool get hasAppLockPin =>
      appLockPinHash.isNotEmpty && appLockPinSalt.isNotEmpty;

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
    bool? appLockEnabled,
    bool? appLockBiometricEnabled,
    String? appLockPinHash,
    String? appLockPinSalt,
    int? appLockTimeoutSeconds,
    bool? dailyBalanceReminderEnabled,
    int? dailyBalanceReminderHour,
    int? dailyBalanceReminderMinute,
    bool? privacyModeEnabled,
    Map<String, double>? assetRates,
    bool? autoCloudBackupEnabled,
    String? autoCloudBackupFrequency,
    int? lastAutoCloudBackupAtMs,
    bool clearLastAutoCloudBackupAtMs = false,
    String? lastAutoCloudBackupHash,
    bool? bankNotificationCaptureEnabled,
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
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockBiometricEnabled:
          appLockBiometricEnabled ?? this.appLockBiometricEnabled,
      appLockPinHash: appLockPinHash ?? this.appLockPinHash,
      appLockPinSalt: appLockPinSalt ?? this.appLockPinSalt,
      appLockTimeoutSeconds:
          appLockTimeoutSeconds ?? this.appLockTimeoutSeconds,
      dailyBalanceReminderEnabled:
          dailyBalanceReminderEnabled ?? this.dailyBalanceReminderEnabled,
      dailyBalanceReminderHour:
          (dailyBalanceReminderHour ?? this.dailyBalanceReminderHour)
              .clamp(0, 23),
      dailyBalanceReminderMinute:
          (dailyBalanceReminderMinute ?? this.dailyBalanceReminderMinute)
              .clamp(0, 59),
      privacyModeEnabled: privacyModeEnabled ?? this.privacyModeEnabled,
      assetRates: assetRates ?? this.assetRates,
      autoCloudBackupEnabled:
          autoCloudBackupEnabled ?? this.autoCloudBackupEnabled,
      autoCloudBackupFrequency:
          autoCloudBackupFrequency ?? this.autoCloudBackupFrequency,
      lastAutoCloudBackupAtMs: clearLastAutoCloudBackupAtMs
          ? null
          : (lastAutoCloudBackupAtMs ?? this.lastAutoCloudBackupAtMs),
      lastAutoCloudBackupHash:
          lastAutoCloudBackupHash ?? this.lastAutoCloudBackupHash,
      bankNotificationCaptureEnabled:
          bankNotificationCaptureEnabled ?? this.bankNotificationCaptureEnabled,
    );
  }

  /// Serializes non-sensitive settings for backup (PIN hash/salt and device-local
  /// backup tracking metadata are intentionally excluded).
  Map<String, dynamic> toBackupJson() => <String, dynamic>{
        'monthStartDay': monthStartDay,
        'weekStartDay': weekStartDay,
        'currencySymbol': currencySymbol,
        'fontScale': fontScale,
        'familyRole': familyRole,
        'userDisplayName': userDisplayName,
        'dailyBalanceReminderEnabled': dailyBalanceReminderEnabled,
        'dailyBalanceReminderHour': dailyBalanceReminderHour,
        'dailyBalanceReminderMinute': dailyBalanceReminderMinute,
        'privacyModeEnabled': privacyModeEnabled,
        'assetRates': assetRates,
        'autoCloudBackupEnabled': autoCloudBackupEnabled,
        'autoCloudBackupFrequency': autoCloudBackupFrequency,
        'bankNotificationCaptureEnabled': bankNotificationCaptureEnabled,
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
        other.activeFamilyId == activeFamilyId &&
        other.appLockEnabled == appLockEnabled &&
        other.appLockBiometricEnabled == appLockBiometricEnabled &&
        other.appLockPinHash == appLockPinHash &&
        other.appLockPinSalt == appLockPinSalt &&
        other.appLockTimeoutSeconds == appLockTimeoutSeconds &&
        other.dailyBalanceReminderEnabled == dailyBalanceReminderEnabled &&
        other.dailyBalanceReminderHour == dailyBalanceReminderHour &&
        other.dailyBalanceReminderMinute == dailyBalanceReminderMinute &&
        other.privacyModeEnabled == privacyModeEnabled &&
        mapEquals(other.assetRates, assetRates) &&
        other.autoCloudBackupEnabled == autoCloudBackupEnabled &&
        other.autoCloudBackupFrequency == autoCloudBackupFrequency &&
        other.lastAutoCloudBackupAtMs == lastAutoCloudBackupAtMs &&
        other.lastAutoCloudBackupHash == lastAutoCloudBackupHash &&
        other.bankNotificationCaptureEnabled == bankNotificationCaptureEnabled;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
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
        appLockEnabled,
        appLockBiometricEnabled,
        appLockPinHash,
        appLockPinSalt,
        appLockTimeoutSeconds,
        dailyBalanceReminderEnabled,
        dailyBalanceReminderHour,
        dailyBalanceReminderMinute,
        privacyModeEnabled,
        ...assetRates.entries.map((e) => Object.hash(e.key, e.value)),
        autoCloudBackupEnabled,
        autoCloudBackupFrequency,
        lastAutoCloudBackupAtMs,
        lastAutoCloudBackupHash,
        bankNotificationCaptureEnabled,
      ]);
}
