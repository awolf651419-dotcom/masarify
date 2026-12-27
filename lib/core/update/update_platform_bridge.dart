import 'package:flutter/services.dart';
import 'package:masarify/core/update/update_models.dart';

/// Platform abstraction for querying installed APK info and triggering native
/// Android installation via `FileProvider`.
abstract class UpdatePlatformBridge {
  Future<InstalledAppInfo> getAppInfo();
  Future<String> getUpdateCacheDir();
  Future<bool> canRequestPackageInstalls();
  Future<void> openUnknownSourcesSettings();
  Future<void> installApk(String filePath);
}

/// Production bridge calling `MainActivity.kt` over `com.masarify.app/updater`.
class MethodChannelUpdateBridge implements UpdatePlatformBridge {
  const MethodChannelUpdateBridge();

  static const MethodChannel _channel = MethodChannel('com.masarify.app/updater');

  @override
  Future<InstalledAppInfo> getAppInfo() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
      if (result == null) return InstalledAppInfo.fallback;
      final versionName =
          (result['versionName'] as String?) ?? kFallbackVersionName;
      final rawCode = result['versionCode'];
      final versionCode =
          rawCode is num ? rawCode.toInt() : kFallbackVersionCode;
      final rawAbis = result['supportedAbis'];
      final supportedAbis = rawAbis is List
          ? rawAbis.map((e) => e.toString()).toList(growable: false)
          : const <String>[];
      return InstalledAppInfo(
        versionName: versionName,
        versionCode: versionCode,
        supportedAbis: supportedAbis,
      );
    } on MissingPluginException {
      return InstalledAppInfo.fallback;
    } on PlatformException {
      return InstalledAppInfo.fallback;
    }
  }

  @override
  Future<String> getUpdateCacheDir() async {
    final path = await _channel.invokeMethod<String>('getUpdateCacheDir');
    if (path == null || path.isEmpty) {
      throw StateError('تعذر الوصول لمجلد التخزين المؤقت للتحديثات');
    }
    return path;
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    try {
      final allowed =
          await _channel.invokeMethod<bool>('canRequestPackageInstalls');
      return allowed ?? true;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> openUnknownSourcesSettings() async {
    await _channel.invokeMethod<bool>('openUnknownSourcesSettings');
  }

  @override
  Future<void> installApk(String filePath) async {
    await _channel.invokeMethod<bool>(
      'installApk',
      <String, Object>{'filePath': filePath},
    );
  }
}

/// In-memory fake bridge for unit and widget tests.
class FakeUpdatePlatformBridge implements UpdatePlatformBridge {
  FakeUpdatePlatformBridge({
    this.appInfo = InstalledAppInfo.fallback,
    this.cacheDir = '',
    this.canInstall = true,
  });

  InstalledAppInfo appInfo;
  String cacheDir;
  bool canInstall;
  String? lastInstalledPath;
  bool openedPermissionSettings = false;

  @override
  Future<InstalledAppInfo> getAppInfo() async => appInfo;

  @override
  Future<String> getUpdateCacheDir() async => cacheDir;

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<void> openUnknownSourcesSettings() async {
    openedPermissionSettings = true;
  }

  @override
  Future<void> installApk(String filePath) async {
    lastInstalledPath = filePath;
  }
}
