import 'package:flutter/services.dart';

/// Platform bridge abstraction for the Android Home Screen Widget and launcher
/// quick-action shortcuts.
abstract class HomeWidgetBridge {
  Future<bool> updateWidgetSummary({
    required String todayTotal,
    required String monthTotal,
    required String netBalance,
    required String currency,
    required bool privacyMode,
  });

  Future<String?> consumePendingAction();

  Future<bool> requestPinWidget();

  void setQuickActionListener(void Function(String action)? listener);
}

/// Default bridge invoking `MethodChannel('com.masarify.app/widget')`.
class MethodChannelHomeWidgetBridge implements HomeWidgetBridge {
  MethodChannelHomeWidgetBridge() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onQuickAction') {
        final action = call.arguments as String?;
        if (action != null && action.isNotEmpty) {
          _listener?.call(action);
        }
      }
    });
  }

  static const MethodChannel _channel =
      MethodChannel('com.masarify.app/widget');
  void Function(String action)? _listener;

  @override
  void setQuickActionListener(void Function(String action)? listener) {
    _listener = listener;
  }

  @override
  Future<bool> updateWidgetSummary({
    required String todayTotal,
    required String monthTotal,
    required String netBalance,
    required String currency,
    required bool privacyMode,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>(
        'updateWidgetSummary',
        <String, Object>{
          'todayTotal': todayTotal,
          'monthTotal': monthTotal,
          'netBalance': netBalance,
          'currency': currency,
          'privacyMode': privacyMode,
        },
      );
      return res == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String?> consumePendingAction() async {
    try {
      return await _channel.invokeMethod<String>('consumePendingAction');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> requestPinWidget() async {
    try {
      final res = await _channel.invokeMethod<bool>('requestPinWidget');
      return res == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Deterministic fake bridge for widget tests.
class FakeHomeWidgetBridge implements HomeWidgetBridge {
  FakeHomeWidgetBridge({this.pendingAction});

  String? pendingAction;
  String? lastTodayTotal;
  String? lastMonthTotal;
  String? lastNetBalance;
  String? lastCurrency;
  bool? lastPrivacyMode;
  int updateCalls = 0;
  int pinWidgetCalls = 0;
  void Function(String action)? listener;

  @override
  void setQuickActionListener(void Function(String action)? listener) {
    this.listener = listener;
  }

  void emitQuickAction(String action) => listener?.call(action);

  @override
  Future<bool> updateWidgetSummary({
    required String todayTotal,
    required String monthTotal,
    required String netBalance,
    required String currency,
    required bool privacyMode,
  }) async {
    updateCalls++;
    lastTodayTotal = todayTotal;
    lastMonthTotal = monthTotal;
    lastNetBalance = netBalance;
    lastCurrency = currency;
    lastPrivacyMode = privacyMode;
    return true;
  }

  @override
  Future<String?> consumePendingAction() async {
    final action = pendingAction;
    pendingAction = null;
    return action;
  }

  @override
  Future<bool> requestPinWidget() async {
    pinWidgetCalls++;
    return true;
  }
}
