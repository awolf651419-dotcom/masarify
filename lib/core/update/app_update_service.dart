import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/core/update/update_platform_bridge.dart';

/// Exception thrown during update downloads or verification with a user-facing
/// Arabic error message.
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when the user cancels an in-progress APK download.
class UpdateDownloadCancelledException implements Exception {
  const UpdateDownloadCancelledException();
}

/// Zero-dependency HTTP updater service supporting `version.json` and GitHub
/// Releases API manifests, streaming APK downloads, ZIP magic-byte checks,
/// optional SHA-256 verification, and native Android FileProvider installation.
class AppUpdateService {
  AppUpdateService({
    UpdatePlatformBridge? bridge,
    HttpClient Function()? httpClientFactory,
  })  : _bridge = bridge ?? const MethodChannelUpdateBridge(),
        _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final UpdatePlatformBridge _bridge;
  final HttpClient Function() _httpClientFactory;

  static const Duration _requestTimeout = Duration(seconds: 15);
  static const List<int> _zipMagicBytes = <int>[0x50, 0x4B, 0x03, 0x04];

  Future<InstalledAppInfo> getInstalledInfo() => _bridge.getAppInfo();

  Future<bool> canRequestPackageInstalls() =>
      _bridge.canRequestPackageInstalls();

  Future<void> openUnknownSourcesSettings() =>
      _bridge.openUnknownSourcesSettings();

  Future<void> installApk(String filePath) => _bridge.installApk(filePath);

  /// Fetches and parses [rawManifestUrl], comparing it with installed version.
  Future<UpdateCheckResult> checkForUpdate(String rawManifestUrl) async {
    final installed = await _bridge.getAppInfo();
    final trimmedUrl = rawManifestUrl.trim();
    if (trimmedUrl.isEmpty) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.notConfigured,
        installedInfo: installed,
      );
    }

    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        installedInfo: installed,
        errorMessage: 'رابط ملف التحديث غير صالح (يجب أن يبدأ بـ https://)',
      );
    }

    final client = _httpClientFactory()..connectionTimeout = _requestTimeout;
    try {
      final request = await client.getUrl(uri).timeout(_requestTimeout);
      request.followRedirects = true;
      request.maxRedirects = 8;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Masarify-Updater/${installed.versionName}',
      );

      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          installedInfo: installed,
          errorMessage:
              'تعذر قراءة بيانات التحديث (رمز الاستجابة ${response.statusCode})',
        );
      }

      final body = await response.transform(utf8.decoder).join().timeout(
            _requestTimeout,
          );
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          installedInfo: installed,
          errorMessage: 'صيغة ملف التحديث غير صالحة (يجب أن يكون JSON)',
        );
      }

      final manifest = UpdateManifest.fromJson(decoded);
      final selected = manifest.selectBestApk(installed.supportedAbis);
      if (selected.url.isEmpty) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          installedInfo: installed,
          errorMessage: 'لم يتم العثور على رابط ملف APK داخل التحديث',
        );
      }

      final isNewer = manifest.isNewerThan(installed);
      return UpdateCheckResult(
        status: isNewer
            ? UpdateCheckStatus.updateAvailable
            : UpdateCheckStatus.upToDate,
        installedInfo: installed,
        manifest: manifest,
      );
    } on FormatException catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        installedInfo: installed,
        errorMessage: 'تعذر قراءة ملف التحديث: ${e.message}',
      );
    } on TimeoutException {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        installedInfo: installed,
        errorMessage: 'انتهت مهلة الاتصال أثناء التحقق من التحديثات',
      );
    } on SocketException {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        installedInfo: installed,
        errorMessage: 'لا يوجد اتصال بالإنترنت حالياً',
      );
    } catch (_) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        installedInfo: installed,
        errorMessage: 'حدث خطأ أثناء التحقق من التحديثات',
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Streams the best APK for [supportedAbis] into cache, validates ZIP/APK
  /// signature bytes and optional SHA-256 checksum, and returns its file path.
  Future<String> downloadApk({
    required UpdateManifest manifest,
    required List<String> supportedAbis,
    required void Function(DownloadProgress progress) onProgress,
    bool Function()? isCancelled,
  }) async {
    final selected = manifest.selectBestApk(supportedAbis);
    if (selected.url.isEmpty) {
      throw const UpdateException('رابط تحميل ملف التحديث غير متاح');
    }

    final downloadUri = Uri.tryParse(selected.url);
    if (downloadUri == null ||
        (downloadUri.scheme != 'http' && downloadUri.scheme != 'https')) {
      throw const UpdateException('رابط تحميل ملف APK غير صالح');
    }

    final cacheDirPath = await _bridge.getUpdateCacheDir();
    final cacheDir = Directory(cacheDirPath);
    if (!cacheDir.existsSync()) {
      cacheDir.createSync(recursive: true);
    }

    // Remove stale APKs from previous attempts.
    for (final entity in cacheDir.listSync()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
        try {
          entity.deleteSync();
        } catch (_) {}
      }
    }

    final safeVersion =
        manifest.versionName.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final targetFile =
        File('${cacheDir.path}${Platform.pathSeparator}masarify-update-$safeVersion.apk');

    final client = _httpClientFactory()..connectionTimeout = _requestTimeout;
    IOSink? sink;
    try {
      final request = await client.getUrl(downloadUri).timeout(_requestTimeout);
      request.followRedirects = true;
      request.maxRedirects = 10;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Masarify-Updater/${manifest.versionName}',
      );

      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw UpdateException(
          'فشل تحميل التحديث (رمز الاستجابة ${response.statusCode})',
        );
      }

      final totalBytes =
          response.contentLength > 0 ? response.contentLength : null;
      var receivedBytes = 0;

      sink = targetFile.openWrite();
      await for (final chunk in response) {
        if (isCancelled?.call() == true) {
          throw const UpdateDownloadCancelledException();
        }
        sink.add(chunk);
        receivedBytes += chunk.length;
        onProgress(
          DownloadProgress(
            receivedBytes: receivedBytes,
            totalBytes: totalBytes,
          ),
        );
      }
      await sink.flush();
      await sink.close();
      sink = null;

      // Reject HTML login/error pages or truncated downloads using APK ZIP header.
      await _verifyApkHeader(targetFile);

      // Verify optional SHA-256 digest.
      final expectedHash = selected.expectedSha256;
      if (expectedHash != null && expectedHash.isNotEmpty) {
        final actualHash = await _computeSha256(targetFile);
        if (actualHash != expectedHash.toLowerCase()) {
          throw const UpdateException(
            'فشل التحقق من سلامة الملف المحمّل (SHA-256 غير مطابق)',
          );
        }
      }

      return targetFile.path;
    } on UpdateDownloadCancelledException {
      await _cleanupFile(sink, targetFile);
      rethrow;
    } on UpdateException {
      await _cleanupFile(sink, targetFile);
      rethrow;
    } on TimeoutException {
      await _cleanupFile(sink, targetFile);
      throw const UpdateException('انتهت مهلة تحميل ملف التحديث');
    } on SocketException {
      await _cleanupFile(sink, targetFile);
      throw const UpdateException('انقطع الاتصال بالإنترنت أثناء التحميل');
    } catch (_) {
      await _cleanupFile(sink, targetFile);
      throw const UpdateException('تعذر تحميل ملف التحديث، حاول مرة أخرى');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _verifyApkHeader(File file) async {
    if (!file.existsSync() || file.lengthSync() < _zipMagicBytes.length) {
      throw const UpdateException('ملف التحديث غير مكتمل أو تالف');
    }
    final raf = await file.open();
    try {
      final header = await raf.read(_zipMagicBytes.length);
      for (var i = 0; i < _zipMagicBytes.length; i++) {
        if (header[i] != _zipMagicBytes[i]) {
          throw const UpdateException(
            'الرابط لم يرجع ملف APK صالح (قد يكون صفحة ويب أو رابط خاص)',
          );
        }
      }
    } finally {
      await raf.close();
    }
  }

  Future<String> _computeSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase();
  }

  Future<void> _cleanupFile(IOSink? sink, File file) async {
    if (sink != null) {
      try {
        await sink.close();
      } catch (_) {}
    }
    if (file.existsSync()) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
  }
}
