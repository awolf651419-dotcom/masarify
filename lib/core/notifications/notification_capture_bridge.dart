import 'package:flutter/services.dart';
import 'package:masarify/data/models/captured_notification_model.dart';

/// Platform bridge abstraction for Android's `NotificationListenerService`.
abstract class NotificationCaptureBridge {
  Future<bool> isListenerPermissionGranted();
  Future<bool> openListenerSettings();
  Future<bool> setCaptureEnabled(bool enabled);
  Future<List<RawCapturedNotification>> drainPendingNotifications();
  void setOnNotificationListener(VoidCallback? listener);
}

/// Default bridge invoking `MethodChannel('com.masarify.app/notifications')`.
class MethodChannelNotificationCaptureBridge
    implements NotificationCaptureBridge {
  MethodChannelNotificationCaptureBridge() {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const MethodChannel _channel =
      MethodChannel('com.masarify.app/notifications');

  VoidCallback? _onNotification;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onNewNotification') {
      _onNotification?.call();
    }
    return null;
  }

  @override
  void setOnNotificationListener(VoidCallback? listener) {
    _onNotification = listener;
  }

  @override
  Future<bool> isListenerPermissionGranted() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('isListenerPermissionGranted');
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openListenerSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>('openListenerSettings');
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> setCaptureEnabled(bool enabled) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setCaptureEnabled',
        <String, bool>{'enabled': enabled},
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<List<RawCapturedNotification>> drainPendingNotifications() async {
    try {
      final rawList = await _channel
          .invokeMethod<List<Object?>>('drainPendingNotifications');
      if (rawList == null || rawList.isEmpty) {
        return const <RawCapturedNotification>[];
      }
      final results = <RawCapturedNotification>[];
      for (final entry in rawList) {
        if (entry is Map) {
          results.add(RawCapturedNotification.fromMap(entry));
        }
      }
      return results;
    } on MissingPluginException {
      return const <RawCapturedNotification>[];
    } on PlatformException {
      return const <RawCapturedNotification>[];
    }
  }
}

/// Deterministic fake notification bridge for unit and widget tests.
class FakeNotificationCaptureBridge implements NotificationCaptureBridge {
  FakeNotificationCaptureBridge({
    this.permissionGranted = true,
    this.captureEnabled = false,
  });

  bool permissionGranted;
  bool captureEnabled;
  int openSettingsCalls = 0;
  final List<RawCapturedNotification> _pending = <RawCapturedNotification>[];
  VoidCallback? _onNotification;

  void emitRaw(RawCapturedNotification raw) {
    _pending.add(raw);
    _onNotification?.call();
  }

  @override
  void setOnNotificationListener(VoidCallback? listener) {
    _onNotification = listener;
  }

  @override
  Future<bool> isListenerPermissionGranted() async => permissionGranted;

  @override
  Future<bool> openListenerSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<bool> setCaptureEnabled(bool enabled) async {
    captureEnabled = enabled;
    return true;
  }

  @override
  Future<List<RawCapturedNotification>> drainPendingNotifications() async {
    final copy = List<RawCapturedNotification>.from(_pending);
    _pending.clear();
    return copy;
  }
}
