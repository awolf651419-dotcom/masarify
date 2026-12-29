import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/repositories/settings_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Holds and persists user preferences (theme, font scale, month/week start,
/// currency, privacy mode, exchange/gold rates, OTA settings, and family role).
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
  double get fontScale => _settings.fontScale;
  FamilyRole get familyRole => FamilyRole.fromKey(_settings.familyRole);
  String get userDisplayName => _settings.userDisplayName;
  String get activeFamilyId => _settings.activeFamilyId;
  bool get appLockEnabled => _settings.appLockEnabled;
  bool get appLockBiometricEnabled => _settings.appLockBiometricEnabled;
  String get appLockPinHash => _settings.appLockPinHash;
  String get appLockPinSalt => _settings.appLockPinSalt;
  bool get hasAppLockPin => _settings.hasAppLockPin;
  int get appLockTimeoutSeconds => _settings.appLockTimeoutSeconds;
  bool get dailyBalanceReminderEnabled => _settings.dailyBalanceReminderEnabled;
  int get dailyBalanceReminderHour => _settings.dailyBalanceReminderHour;
  int get dailyBalanceReminderMinute => _settings.dailyBalanceReminderMinute;
  bool get privacyModeEnabled => _settings.privacyModeEnabled;
  Map<String, double> get assetRates =>
      Map<String, double>.unmodifiable(_settings.assetRates);
  bool get autoCloudBackupEnabled => _settings.autoCloudBackupEnabled;
  AutoBackupFrequency get autoCloudBackupFrequency =>
      AutoBackupFrequency.fromKey(_settings.autoCloudBackupFrequency);
  DateTime? get lastAutoCloudBackupAt => _settings.lastAutoCloudBackupAtMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(_settings.lastAutoCloudBackupAtMs!);
  String get lastAutoCloudBackupHash => _settings.lastAutoCloudBackupHash;
  bool get bankNotificationCaptureEnabled =>
      _settings.bankNotificationCaptureEnabled;

  Future<void> load() async {
    _settings = await _repository.load();
    CurrencyFormatter.privacyMode = _settings.privacyModeEnabled;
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

  Future<void> setPrivacyMode(bool enabled) async {
    if (_settings.privacyModeEnabled == enabled &&
        CurrencyFormatter.privacyMode == enabled) {
      return;
    }
    _settings = _settings.copyWith(privacyModeEnabled: enabled);
    CurrencyFormatter.privacyMode = enabled;
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> togglePrivacyMode() =>
      setPrivacyMode(!_settings.privacyModeEnabled);

  Future<void> setAssetRate(String unitCode, double rate) async {
    final normalized = unitCode.trim().toUpperCase();
    if (normalized.isEmpty || rate <= 0) return;
    final next = Map<String, double>.from(_settings.assetRates)
      ..[normalized] = rate;
    await setAssetRates(next);
  }

  Future<void> setAssetRates(Map<String, double> rates) async {
    final sanitized = <String, double>{
      for (final entry in rates.entries)
        if (entry.value > 0) entry.key.trim().toUpperCase(): entry.value,
    };
    _settings = _settings.copyWith(assetRates: sanitized);
    notifyListeners();
    await _repository.save(_settings);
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

  Future<void> setFontScale(double scale) async {
    final clamped = double.parse(scale.clamp(0.85, 1.35).toStringAsFixed(2));
    if ((_settings.fontScale - clamped).abs() < 0.001) return;
    _settings = _settings.copyWith(fontScale: clamped);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setFamilyRole(FamilyRole role) async {
    if (_settings.familyRole == role.key) return;
    _settings = _settings.copyWith(familyRole: role.key);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setUserDisplayName(String name) async {
    final trimmed = name.trim();
    if (_settings.userDisplayName == trimmed) return;
    _settings = _settings.copyWith(userDisplayName: trimmed);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setActiveFamilyId(String familyId) async {
    if (_settings.activeFamilyId == familyId) return;
    _settings = _settings.copyWith(activeFamilyId: familyId);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setAppLockPin({
    required String pinHash,
    required String pinSalt,
    bool enabled = true,
  }) async {
    _settings = _settings.copyWith(
      appLockEnabled: enabled,
      appLockPinHash: pinHash,
      appLockPinSalt: pinSalt,
    );
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> disableAppLock() async {
    _settings = _settings.copyWith(
      appLockEnabled: false,
      appLockBiometricEnabled: false,
      appLockPinHash: '',
      appLockPinSalt: '',
    );
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setAppLockBiometricEnabled(bool enabled) async {
    if (_settings.appLockBiometricEnabled == enabled) return;
    _settings = _settings.copyWith(appLockBiometricEnabled: enabled);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setAppLockTimeoutSeconds(int seconds) async {
    final clamped = seconds < 0 ? 0 : seconds;
    if (_settings.appLockTimeoutSeconds == clamped) return;
    _settings = _settings.copyWith(appLockTimeoutSeconds: clamped);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setDailyBalanceReminder({
    required bool enabled,
    int? hour,
    int? minute,
  }) async {
    _settings = _settings.copyWith(
      dailyBalanceReminderEnabled: enabled,
      dailyBalanceReminderHour: hour,
      dailyBalanceReminderMinute: minute,
    );
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setAutoCloudBackup({
    required bool enabled,
    AutoBackupFrequency? frequency,
  }) async {
    final freqKey = (frequency ?? autoCloudBackupFrequency).key;
    if (_settings.autoCloudBackupEnabled == enabled &&
        _settings.autoCloudBackupFrequency == freqKey) {
      return;
    }
    _settings = _settings.copyWith(
      autoCloudBackupEnabled: enabled,
      autoCloudBackupFrequency: freqKey,
    );
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> recordAutoCloudBackupSuccess(
    DateTime at,
    String payloadHash,
  ) async {
    _settings = _settings.copyWith(
      lastAutoCloudBackupAtMs: at.millisecondsSinceEpoch,
      lastAutoCloudBackupHash: payloadHash,
    );
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> setBankNotificationCaptureEnabled(bool enabled) async {
    if (_settings.bankNotificationCaptureEnabled == enabled) return;
    _settings = _settings.copyWith(bankNotificationCaptureEnabled: enabled);
    notifyListeners();
    await _repository.save(_settings);
  }

  Future<void> applyBackupSettings(Map<String, dynamic> json) async {
    Map<String, double>? restoredRates;
    final rawRates = json['assetRates'];
    if (rawRates is Map) {
      restoredRates = <String, double>{};
      rawRates.forEach((k, v) {
        if (k is String && v is num && v > 0) {
          restoredRates![k] = v.toDouble();
        }
      });
    }

    final next = _settings.copyWith(
      monthStartDay: (json['monthStartDay'] as num?)?.toInt(),
      weekStartDay: (json['weekStartDay'] as num?)?.toInt(),
      currencySymbol: json['currencySymbol'] as String?,
      fontScale: (json['fontScale'] as num?)?.toDouble(),
      familyRole: json['familyRole'] as String?,
      userDisplayName: json['userDisplayName'] as String?,
      dailyBalanceReminderEnabled:
          json['dailyBalanceReminderEnabled'] as bool?,
      dailyBalanceReminderHour:
          (json['dailyBalanceReminderHour'] as num?)?.toInt(),
      dailyBalanceReminderMinute:
          (json['dailyBalanceReminderMinute'] as num?)?.toInt(),
      privacyModeEnabled: json['privacyModeEnabled'] as bool?,
      assetRates: restoredRates,
      autoCloudBackupEnabled: json['autoCloudBackupEnabled'] as bool?,
      autoCloudBackupFrequency: json['autoCloudBackupFrequency'] as String?,
      bankNotificationCaptureEnabled:
          json['bankNotificationCaptureEnabled'] as bool?,
    );
    _settings = next;
    CurrencyFormatter.privacyMode = _settings.privacyModeEnabled;
    notifyListeners();
    await _repository.save(_settings);
  }
}
