import 'dart:convert';

import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Repository contract for persisting user settings.
abstract class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}

/// SharedPreferences implementation of [SettingsRepository].
class SharedPrefsSettingsRepository implements SettingsRepository {
  static const String _themeModeKey = 'masarify_theme_mode';
  static const String _monthStartDayKey = 'masarify_month_start_day';
  static const String _weekStartDayKey = 'masarify_week_start_day';
  static const String _currencySymbolKey = 'masarify_currency_symbol';
  static const String _updateManifestUrlKey = 'masarify_update_manifest_url';
  static const String _autoCheckUpdatesKey = 'masarify_auto_check_updates';
  static const String _fontScaleKey = 'masarify_font_scale';
  static const String _familyRoleKey = 'masarify_family_role';
  static const String _userDisplayNameKey = 'masarify_user_display_name';
  static const String _activeFamilyIdKey = 'masarify_active_family_id';
  static const String _appLockEnabledKey = 'masarify_app_lock_enabled';
  static const String _appLockBiometricKey = 'masarify_app_lock_biometric';
  static const String _appLockPinHashKey = 'masarify_app_lock_pin_hash';
  static const String _appLockPinSaltKey = 'masarify_app_lock_pin_salt';
  static const String _appLockTimeoutKey = 'masarify_app_lock_timeout';
  static const String _balanceReminderEnabledKey = 'masarify_bal_reminder_enabled';
  static const String _balanceReminderHourKey = 'masarify_bal_reminder_hour';
  static const String _balanceReminderMinuteKey = 'masarify_bal_reminder_minute';
  static const String _privacyModeKey = 'masarify_privacy_mode';
  static const String _assetRatesKey = 'masarify_asset_rates';
  static const String _autoCloudBackupEnabledKey =
      'masarify_auto_cloud_backup_enabled';
  static const String _autoCloudBackupFreqKey =
      'masarify_auto_cloud_backup_freq';
  static const String _lastAutoCloudBackupMsKey =
      'masarify_last_auto_cloud_backup_ms';
  static const String _lastAutoCloudBackupHashKey =
      'masarify_last_auto_cloud_backup_hash';
  static const String _bankNotifCaptureEnabledKey =
      'masarify_bank_notif_capture_enabled';

  @override
  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeName = prefs.getString(_themeModeKey);
    final themeMode = ThemeMode.values.firstWhere(
      (mode) => mode.name == themeName,
      orElse: () => ThemeMode.system,
    );
    final monthStartDay = (prefs.getInt(_monthStartDayKey) ?? 1).clamp(1, 31);
    final weekStartDay = prefs.getInt(_weekStartDayKey) ?? DateTime.saturday;
    final currencySymbol = prefs.getString(_currencySymbolKey) ?? 'ج.م';
    final updateManifestUrl = resolveEffectiveUpdateManifestUrl(
      prefs.getString(_updateManifestUrlKey),
    );
    final autoCheckUpdates = prefs.getBool(_autoCheckUpdatesKey) ?? true;
    final fontScale = (prefs.getDouble(_fontScaleKey) ?? 1.0).clamp(0.85, 1.35);
    final familyRole = prefs.getString(_familyRoleKey) ?? 'father';
    final userDisplayName = prefs.getString(_userDisplayNameKey) ?? '';
    final activeFamilyId = prefs.getString(_activeFamilyIdKey) ?? '';
    final appLockEnabled = prefs.getBool(_appLockEnabledKey) ?? false;
    final appLockBiometric = prefs.getBool(_appLockBiometricKey) ?? false;
    final appLockPinHash = prefs.getString(_appLockPinHashKey) ?? '';
    final appLockPinSalt = prefs.getString(_appLockPinSaltKey) ?? '';
    final appLockTimeout = prefs.getInt(_appLockTimeoutKey) ?? 0;
    final reminderEnabled = prefs.getBool(_balanceReminderEnabledKey) ?? false;
    final reminderHour = (prefs.getInt(_balanceReminderHourKey) ?? 21).clamp(0, 23);
    final reminderMinute =
        (prefs.getInt(_balanceReminderMinuteKey) ?? 0).clamp(0, 59);
    final privacyMode = prefs.getBool(_privacyModeKey) ?? false;
    final autoCloudBackupEnabled =
        prefs.getBool(_autoCloudBackupEnabledKey) ?? false;
    final autoCloudBackupFreq =
        prefs.getString(_autoCloudBackupFreqKey) ?? 'daily';
    final lastAutoCloudBackupMs = prefs.getInt(_lastAutoCloudBackupMsKey);
    final lastAutoCloudBackupHash =
        prefs.getString(_lastAutoCloudBackupHashKey) ?? '';
    final bankNotifCaptureEnabled =
        prefs.getBool(_bankNotifCaptureEnabledKey) ?? false;
    final rawRates = prefs.getString(_assetRatesKey);
    final assetRates = <String, double>{};
    if (rawRates != null && rawRates.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawRates);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k is String && v is num && v > 0) {
              assetRates[k] = v.toDouble();
            }
          });
        }
      } catch (_) {
        // Ignore corrupted preference payload and fall back to defaults.
      }
    }

    return AppSettings(
      themeMode: themeMode,
      monthStartDay: monthStartDay,
      weekStartDay: weekStartDay,
      currencySymbol: currencySymbol,
      updateManifestUrl: updateManifestUrl,
      autoCheckUpdates: autoCheckUpdates,
      fontScale: fontScale,
      familyRole: familyRole,
      userDisplayName: userDisplayName,
      activeFamilyId: activeFamilyId,
      appLockEnabled: appLockEnabled,
      appLockBiometricEnabled: appLockBiometric,
      appLockPinHash: appLockPinHash,
      appLockPinSalt: appLockPinSalt,
      appLockTimeoutSeconds: appLockTimeout,
      dailyBalanceReminderEnabled: reminderEnabled,
      dailyBalanceReminderHour: reminderHour,
      dailyBalanceReminderMinute: reminderMinute,
      privacyModeEnabled: privacyMode,
      assetRates: assetRates,
      autoCloudBackupEnabled: autoCloudBackupEnabled,
      autoCloudBackupFrequency: autoCloudBackupFreq,
      lastAutoCloudBackupAtMs: lastAutoCloudBackupMs,
      lastAutoCloudBackupHash: lastAutoCloudBackupHash,
      bankNotificationCaptureEnabled: bankNotifCaptureEnabled,
    );
  }

  @override
  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, settings.themeMode.name);
    await prefs.setInt(_monthStartDayKey, settings.monthStartDay.clamp(1, 31));
    await prefs.setInt(_weekStartDayKey, settings.weekStartDay);
    await prefs.setString(_currencySymbolKey, settings.currencySymbol);
    await prefs.setString(_updateManifestUrlKey, settings.updateManifestUrl);
    await prefs.setBool(_autoCheckUpdatesKey, settings.autoCheckUpdates);
    await prefs.setDouble(_fontScaleKey, settings.fontScale.clamp(0.85, 1.35));
    await prefs.setString(_familyRoleKey, settings.familyRole);
    await prefs.setString(_userDisplayNameKey, settings.userDisplayName);
    await prefs.setString(_activeFamilyIdKey, settings.activeFamilyId);
    await prefs.setBool(_appLockEnabledKey, settings.appLockEnabled);
    await prefs.setBool(
      _appLockBiometricKey,
      settings.appLockBiometricEnabled,
    );
    await prefs.setString(_appLockPinHashKey, settings.appLockPinHash);
    await prefs.setString(_appLockPinSaltKey, settings.appLockPinSalt);
    await prefs.setInt(_appLockTimeoutKey, settings.appLockTimeoutSeconds);
    await prefs.setBool(
      _balanceReminderEnabledKey,
      settings.dailyBalanceReminderEnabled,
    );
    await prefs.setInt(
      _balanceReminderHourKey,
      settings.dailyBalanceReminderHour.clamp(0, 23),
    );
    await prefs.setInt(
      _balanceReminderMinuteKey,
      settings.dailyBalanceReminderMinute.clamp(0, 59),
    );
    await prefs.setBool(_privacyModeKey, settings.privacyModeEnabled);
    await prefs.setString(_assetRatesKey, jsonEncode(settings.assetRates));
    await prefs.setBool(
      _autoCloudBackupEnabledKey,
      settings.autoCloudBackupEnabled,
    );
    await prefs.setString(
      _autoCloudBackupFreqKey,
      settings.autoCloudBackupFrequency,
    );
    if (settings.lastAutoCloudBackupAtMs != null) {
      await prefs.setInt(
        _lastAutoCloudBackupMsKey,
        settings.lastAutoCloudBackupAtMs!,
      );
    } else {
      await prefs.remove(_lastAutoCloudBackupMsKey);
    }
    await prefs.setString(
      _lastAutoCloudBackupHashKey,
      settings.lastAutoCloudBackupHash,
    );
    await prefs.setBool(
      _bankNotifCaptureEnabledKey,
      settings.bankNotificationCaptureEnabled,
    );
  }
}

/// In-memory implementation of [SettingsRepository] for tests.
class InMemorySettingsRepository implements SettingsRepository {
  InMemorySettingsRepository({AppSettings initial = const AppSettings()})
      : _settings = initial;

  AppSettings _settings;

  @override
  Future<AppSettings> load() async => _settings;

  @override
  Future<void> save(AppSettings settings) async {
    _settings = settings;
  }
}
