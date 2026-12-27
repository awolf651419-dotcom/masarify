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
    final updateManifestUrl =
        prefs.getString(_updateManifestUrlKey) ?? kDefaultUpdateManifestUrl;
    final autoCheckUpdates = prefs.getBool(_autoCheckUpdatesKey) ?? true;

    return AppSettings(
      themeMode: themeMode,
      monthStartDay: monthStartDay,
      weekStartDay: weekStartDay,
      currencySymbol: currencySymbol,
      updateManifestUrl: updateManifestUrl,
      autoCheckUpdates: autoCheckUpdates,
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
