import 'package:flutter/services.dart';

/// Platform bridge abstraction for scheduling daily balance reminder notifications.
abstract class ReminderPlatformBridge {
  Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  });

  Future<bool> cancelDailyReminder();
}

/// Default bridge invoking `MethodChannel('com.masarify.app/reminders')`.
class MethodChannelReminderBridge implements ReminderPlatformBridge {
  MethodChannelReminderBridge();

  static const MethodChannel _channel =
      MethodChannel('com.masarify.app/reminders');

  @override
  Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'scheduleDailyReminder',
        <String, Object>{
          'hour': hour,
          'minute': minute,
          'title': title,
          'body': body,
        },
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> cancelDailyReminder() async {
    try {
      final result = await _channel.invokeMethod<bool>('cancelDailyReminder');
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Deterministic fake reminder bridge for tests.
class FakeReminderPlatformBridge implements ReminderPlatformBridge {
  bool scheduled = false;
  int? lastHour;
  int? lastMinute;
  int cancelCalls = 0;

  @override
  Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    scheduled = true;
    lastHour = hour;
    lastMinute = minute;
    return true;
  }

  @override
  Future<bool> cancelDailyReminder() async {
    scheduled = false;
    cancelCalls++;
    return true;
  }
}
