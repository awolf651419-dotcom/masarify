import 'package:material_ui/material_ui.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:masarify/data/repositories/settings_repository.dart';

/// Holds and persists user preferences (theme, month start day, week start,
/// and currency symbol).
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._repository);

  final SettingsRepository _repository;

  AppSettings _settings = const AppSettings();
  bool _loaded = false;

  AppSettings get settings => _settings;
  bool get isLoaded => _loaded;
  ThemeMode get themeMode => _settings.themeMode;
  int get monthStartDay => _settings.monthStartDay;
  int get weekStartDay => _settings.weekStartDay;
  String get currencySymbol => _settings.currencySymbol;
  String get updateManifestUrl => _settings.updateManifestUrl;
  bool get autoCheckUpdates => _settings.autoCheckUpdates;

  Future<void> load() async {
    _settings = await _repository.load();
    _loaded = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_settings.themeMode == mode) return;
    _settings = _settings.copyWith(themeMode: mode);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> toggleDarkMode(Brightness currentBrightness) async {
    final nextMode = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    await setThemeMode(nextMode);
  }

  Future<void> setMonthStartDay(int day) async {
    final clamped = day.clamp(1, 31);
    if (_settings.monthStartDay == clamped) return;
    _settings = _settings.copyWith(monthStartDay: clamped);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setWeekStartDay(int weekday) async {
    if (_settings.weekStartDay == weekday) return;
    _settings = _settings.copyWith(weekStartDay: weekday);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setCurrencySymbol(String symbol) async {
    final trimmed = symbol.trim();
    if (trimmed.isEmpty || _settings.currencySymbol == trimmed) return;
    _settings = _settings.copyWith(currencySymbol: trimmed);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setUpdateManifestUrl(String url) async {
    final trimmed = url.trim();
    if (_settings.updateManifestUrl == trimmed) return;
    _settings = _settings.copyWith(updateManifestUrl: trimmed);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setAutoCheckUpdates(bool enabled) async {
    if (_settings.autoCheckUpdates == enabled) return;
    _settings = _settings.copyWith(autoCheckUpdates: enabled);
    notifyListeners();
    await _repository.save(_settings);
  }
}
