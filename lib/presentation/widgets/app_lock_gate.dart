import 'package:masarify/core/security/app_lock_service.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Wraps the app shell with PIN + biometric lock on cold start and resume after
/// the configured background timeout.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _isLocked = false;
  bool _initialized = false;
  bool _bioAvailable = false;
  bool _bioInProgress = false;
  DateTime? _backgroundedAt;
  String _enteredPin = '';
  String? _errorText;
  SettingsProvider? _settingsListenerTarget;
  static const int _maxPinLength = 6;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _settingsListenerTarget?.removeListener(_onSettingsReady);
    _settingsListenerTarget = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final settings = context.read<SettingsProvider>();
      if (settings.isLoaded) {
        _checkInitialLock(settings);
      } else if (_settingsListenerTarget != settings) {
        // Re-check once settings finish loading.
        _settingsListenerTarget?.removeListener(_onSettingsReady);
        _settingsListenerTarget = settings;
        settings.addListener(_onSettingsReady);
      }
    }
  }

  void _onSettingsReady() {
    if (!mounted) return;
    final settings = _settingsListenerTarget ?? context.read<SettingsProvider>();
    if (settings.isLoaded && !_initialized) {
      _settingsListenerTarget?.removeListener(_onSettingsReady);
      _settingsListenerTarget = null;
      _checkInitialLock(settings);
    }
  }

  Future<void> _checkInitialLock(SettingsProvider settings) async {
    _initialized = true;
    final shouldLock = settings.appLockEnabled && settings.hasAppLockPin;
    final canBio = await context.read<AppLockService>().canUseBiometrics();
    if (!mounted) return;
    setState(() {
      _bioAvailable = canBio;
      _isLocked = shouldLock;
    });
    if (shouldLock && settings.appLockBiometricEnabled && canBio) {
      await _triggerBiometric();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final settings = context.read<SettingsProvider>();
    if (!settings.appLockEnabled || !settings.hasAppLockPin) return;

    if (state == AppLifecycleState.paused) {
      if (!_isLocked) {
        _backgroundedAt ??= DateTime.now();
      }
    } else if (state == AppLifecycleState.resumed) {
      final bg = _backgroundedAt;
      _backgroundedAt = null;
      if (bg == null || _isLocked) return;
      final elapsed = DateTime.now().difference(bg).inSeconds;
      if (elapsed >= settings.appLockTimeoutSeconds) {
        setState(() {
          _isLocked = true;
          _enteredPin = '';
          _errorText = null;
        });
        if (settings.appLockBiometricEnabled && _bioAvailable) {
          _triggerBiometric();
        }
      }
    }
  }

  Future<void> _triggerBiometric() async {
    if (_bioInProgress) return;
    _bioInProgress = true;
    try {
      final ok = await context.read<AppLockService>().authenticateWithBiometrics();
      if (!mounted) return;
      if (ok) {
        setState(() {
          _isLocked = false;
          _enteredPin = '';
          _errorText = null;
        });
      }
    } finally {
      _bioInProgress = false;
    }
  }

  void _onDigit(String digit) {
    if (_enteredPin.length >= _maxPinLength) return;
    setState(() {
      _errorText = null;
      _enteredPin += digit;
    });

    final settings = context.read<SettingsProvider>();
    final service = context.read<AppLockService>();
    if (_enteredPin.length >= 4 &&
        service.verifyPin(
          _enteredPin,
          hash: settings.appLockPinHash,
          salt: settings.appLockPinSalt,
        )) {
      setState(() {
        _isLocked = false;
        _enteredPin = '';
        _errorText = null;
      });
    }
  }

  void _onBackspace() {
    if (_enteredPin.isEmpty) return;
    setState(() {
      _errorText = null;
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
    });
  }

  void _onSubmitPin() {
    final settings = context.read<SettingsProvider>();
    final service = context.read<AppLockService>();
    if (service.verifyPin(
      _enteredPin,
      hash: settings.appLockPinHash,
      salt: settings.appLockPinSalt,
    )) {
      setState(() {
        _isLocked = false;
        _enteredPin = '';
        _errorText = null;
      });
    } else {
      setState(() {
        _enteredPin = '';
        _errorText = 'الرمز السري غير صحيح، حاول مرة أخرى';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    if (!_initialized || !settings.appLockEnabled || !settings.hasAppLockPin || !_isLocked) {
      return widget.child;
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showBio = settings.appLockBiometricEnabled;

    return Scaffold(
      key: const Key('app_lock_screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_rounded,
                      size: 34,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'مصاريفي مقفول',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'أدخل الرمز السري أو استخدم البصمة للمتابعة',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 22),
                  // PIN dot indicator
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List<Widget>.generate(
                        _enteredPin.length < 4 ? 4 : _enteredPin.length,
                        (idx) {
                          final filled = idx < _enteredPin.length;
                          return Container(
                            width: 14,
                            height: 14,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: filled
                                  ? colors.primary
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _errorText != null
                                    ? colors.error
                                    : colors.primary,
                                width: 1.8,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 22,
                    child: _errorText != null
                        ? Text(
                            _errorText!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  // Keypad
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      children: <Widget>[
                        for (final row in const <List<String>>[
                          <String>['1', '2', '3'],
                          <String>['4', '5', '6'],
                          <String>['7', '8', '9'],
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: row
                                  .map((d) => _PinKeyButton(
                                        key: Key('lock_key_$d'),
                                        label: d,
                                        onTap: () => _onDigit(d),
                                      ))
                                  .toList(),
                            ),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            SizedBox(
                              width: 72,
                              height: 60,
                              child: showBio
                                  ? IconButton(
                                      key: const Key('lock_biometric_button'),
                                      tooltip: 'فتح بالبصمة',
                                      icon: Icon(
                                        Icons.fingerprint_rounded,
                                        size: 32,
                                        color: colors.primary,
                                      ),
                                      onPressed: _triggerBiometric,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            _PinKeyButton(
                              key: const Key('lock_key_0'),
                              label: '0',
                              onTap: () => _onDigit('0'),
                            ),
                            SizedBox(
                              width: 72,
                              height: 60,
                              child: IconButton(
                                key: const Key('lock_key_back'),
                                tooltip: 'حذف',
                                icon: const Icon(Icons.backspace_outlined),
                                onPressed: _onBackspace,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_enteredPin.length >= 4)
                    FilledButton.icon(
                      key: const Key('lock_submit_pin_button'),
                      onPressed: _onSubmitPin,
                      icon: const Icon(Icons.lock_open_rounded),
                      label: const Text('فتح'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinKeyButton extends StatelessWidget {
  const _PinKeyButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: SizedBox(
        width: 64,
        height: 60,
        child: Material(
          color: colors.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Center(
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
