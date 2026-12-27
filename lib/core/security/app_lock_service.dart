import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Platform bridge abstraction for Android biometric authentication.
abstract class SecurityPlatformBridge {
  Future<bool> canCheckBiometrics();

  Future<bool> authenticateBiometric({
    required String title,
    required String subtitle,
    required String cancelText,
  });
}

/// Default bridge invoking `MethodChannel('com.masarify.app/security')`.
class MethodChannelSecurityBridge implements SecurityPlatformBridge {
  MethodChannelSecurityBridge();

  static const MethodChannel _channel =
      MethodChannel('com.masarify.app/security');

  @override
  Future<bool> canCheckBiometrics() async {
    try {
      final result = await _channel.invokeMethod<bool>('canCheckBiometrics');
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> authenticateBiometric({
    required String title,
    required String subtitle,
    required String cancelText,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'authenticateBiometric',
        <String, String>{
          'title': title,
          'subtitle': subtitle,
          'cancelText': cancelText,
        },
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Deterministic fake bridge for unit and widget tests.
class FakeSecurityBridge implements SecurityPlatformBridge {
  FakeSecurityBridge({
    this.biometricsAvailable = true,
    this.authenticateResult = true,
  });

  bool biometricsAvailable;
  bool authenticateResult;
  int authenticateCalls = 0;

  @override
  Future<bool> canCheckBiometrics() async => biometricsAvailable;

  @override
  Future<bool> authenticateBiometric({
    required String title,
    required String subtitle,
    required String cancelText,
  }) async {
    authenticateCalls++;
    return authenticateResult;
  }
}

/// Handles salted SHA-256 PIN hashing/verification and biometric unlock.
class AppLockService {
  AppLockService({SecurityPlatformBridge? bridge})
      : _bridge = bridge ?? MethodChannelSecurityBridge();

  final SecurityPlatformBridge _bridge;

  String generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }

  String hashPin(String pin, String salt) {
    final payload = utf8.encode('$salt::masarify_pin::$pin');
    return sha256.convert(payload).toString();
  }

  bool verifyPin(
    String pin, {
    required String hash,
    required String salt,
  }) {
    if (pin.isEmpty || hash.isEmpty || salt.isEmpty) return false;
    final candidate = hashPin(pin, salt);
    if (candidate.length != hash.length) return false;
    // Constant-time string comparison to avoid timing side channels.
    var diff = 0;
    for (var i = 0; i < candidate.length; i++) {
      diff |= candidate.codeUnitAt(i) ^ hash.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<bool> canUseBiometrics() => _bridge.canCheckBiometrics();

  Future<bool> authenticateWithBiometrics({
    String title = 'فتح تطبيق مصاريفي',
    String subtitle = 'استخدم البصمة للوصول إلى بياناتك المالية',
    String cancelText = 'استخدام الرمز السري',
  }) {
    return _bridge.authenticateBiometric(
      title: title,
      subtitle: subtitle,
      cancelText: cancelText,
    );
  }
}
