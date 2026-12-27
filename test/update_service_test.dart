import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/update/app_update_service.dart';
import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/core/update/update_platform_bridge.dart';

void main() {
  group('UpdateManifest', () {
    test('parses custom version.json manifest and selects arm64 APK', () {
      final manifest = UpdateManifest.fromJson(<String, dynamic>{
        'versionCode': 3,
        'versionName': '1.2.0',
        'arm64ApkUrl': 'https://example.com/masarify-v1.2.0-arm64.apk',
        'universalApkUrl': 'https://example.com/masarify-v1.2.0.apk',
        'arm64Sha256': 'SHA256:AABBCC',
        'sha256': 'ddeeff',
        'releaseNotes': 'تحسينات في الأداء',
        'mandatory': true,
      });

      expect(manifest.versionCode, 3);
      expect(manifest.versionName, '1.2.0');
      expect(manifest.mandatory, isTrue);

      final arm64 = manifest.selectBestApk(const <String>['arm64-v8a']);
      expect(arm64.url, 'https://example.com/masarify-v1.2.0-arm64.apk');
      expect(arm64.expectedSha256, 'aabbcc');

      final legacy = manifest.selectBestApk(const <String>['armeabi-v7a']);
      expect(legacy.url, 'https://example.com/masarify-v1.2.0.apk');
      expect(legacy.expectedSha256, 'ddeeff');
    });

    test('parses GitHub Releases API JSON payload', () {
      final manifest = UpdateManifest.fromJson(<String, dynamic>{
        'tag_name': 'v1.2.0+3',
        'body': 'إضافة الميزانية الشهرية',
        'published_at': '2026-12-27T12:00:00Z',
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'masarify-v1.2.0-arm64.apk',
            'browser_download_url':
                'https://github.com/user/masarify/releases/download/v1.2.0/masarify-v1.2.0-arm64.apk',
          },
          <String, dynamic>{
            'name': 'masarify-v1.2.0.apk',
            'browser_download_url':
                'https://github.com/user/masarify/releases/download/v1.2.0/masarify-v1.2.0.apk',
          },
        ],
      });

      expect(manifest.versionName, '1.2.0');
      expect(manifest.versionCode, 3);
      expect(manifest.releaseNotes, 'إضافة الميزانية الشهرية');
      expect(
        manifest.selectBestApk(const <String>['arm64-v8a']).url,
        endsWith('masarify-v1.2.0-arm64.apk'),
      );
      expect(
        manifest.selectBestApk(const <String>['x86_64']).url,
        endsWith('masarify-v1.2.0.apk'),
      );
    });

    test('isNewerThan compares semver first and handles split-ABI version codes', () {
      const installed = InstalledAppInfo(
        versionName: '1.1.0',
        versionCode: 2,
        supportedAbis: <String>['arm64-v8a'],
      );
      const oldSplitInstalled = InstalledAppInfo(
        versionName: '1.0.0',
        versionCode: 2001,
        supportedAbis: <String>['arm64-v8a'],
      );

      expect(
        const UpdateManifest(versionCode: 3, versionName: '1.2.0')
            .isNewerThan(installed),
        isTrue,
      );
      expect(
        const UpdateManifest(versionCode: 2, versionName: '1.1.0')
            .isNewerThan(installed),
        isFalse,
      );
      expect(
        const UpdateManifest(versionCode: 5, versionName: '1.0.9')
            .isNewerThan(installed),
        isFalse,
      );
      expect(
        const UpdateManifest(versionCode: 3, versionName: '1.1.0')
            .isNewerThan(installed),
        isTrue,
      );
      expect(
        const UpdateManifest(versionCode: 2, versionName: '1.0.0')
            .isNewerThan(oldSplitInstalled),
        isTrue,
      );
    });

    test('normalizes Google Drive share URLs without modifying direct URLs', () {
      expect(
        UpdateManifest.normalizeDownloadUrl(
          'https://drive.google.com/file/d/ABC123xyz/view?usp=drivesdk',
        ),
        'https://drive.usercontent.google.com/download?id=ABC123xyz&export=download&confirm=t',
      );
      expect(
        UpdateManifest.normalizeDownloadUrl(
          'https://drive.google.com/open?id=XYZ789',
        ),
        'https://drive.usercontent.google.com/download?id=XYZ789&export=download&confirm=t',
      );
      expect(
        UpdateManifest.normalizeDownloadUrl(
          'https://github.com/u/r/releases/download/v2/app.apk',
        ),
        'https://github.com/u/r/releases/download/v2/app.apk',
      );
    });
  });

  group('AppUpdateService with local HttpServer', () {
    late HttpServer server;
    late Directory tempDir;
    late FakeUpdatePlatformBridge bridge;
    late AppUpdateService service;

    final fakeApkBytes = <int>[
      0x50, 0x4B, 0x03, 0x04, // ZIP/APK magic bytes
      ...List<int>.generate(256, (i) => i % 256),
    ];
    late String fakeApkSha256;

    setUp(() async {
      fakeApkSha256 = sha256.convert(fakeApkBytes).toString();
      tempDir = await Directory.systemTemp.createTemp('masarify_update_test_');
      bridge = FakeUpdatePlatformBridge(
        appInfo: const InstalledAppInfo(
          versionName: '1.1.0',
          versionCode: 2,
          supportedAbis: <String>['arm64-v8a'],
        ),
        cacheDir: tempDir.path,
      );
      service = AppUpdateService(bridge: bridge);

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final baseUrl = 'http://127.0.0.1:${server.port}';

      server.listen((HttpRequest request) async {
        switch (request.uri.path) {
          case '/version.json':
            request.response.headers.contentType = ContentType.json;
            request.response.write(
              jsonEncode(<String, dynamic>{
                'versionCode': 3,
                'versionName': '1.2.0',
                'arm64ApkUrl': '$baseUrl/app-arm64.apk',
                'arm64Sha256': fakeApkSha256,
                'releaseNotes': 'تحديث اختباري',
              }),
            );
            break;
          case '/app-arm64.apk':
            request.response.headers.contentType =
                ContentType('application', 'vnd.android.package-archive');
            request.response.contentLength = fakeApkBytes.length;
            request.response.add(fakeApkBytes);
            break;
          case '/html-error.apk':
            request.response.headers.contentType = ContentType.html;
            request.response.write('<html><body>Login required</body></html>');
            break;
          default:
            request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('checks manifest, downloads APK, verifies header & SHA-256', () async {
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final check = await service.checkForUpdate('$baseUrl/version.json');
      expect(check.status, UpdateCheckStatus.updateAvailable);
      expect(check.manifest?.versionName, '1.2.0');

      final progressEvents = <DownloadProgress>[];
      final path = await service.downloadApk(
        manifest: check.manifest!,
        supportedAbis: const <String>['arm64-v8a'],
        onProgress: progressEvents.add,
      );

      expect(File(path).existsSync(), isTrue);
      expect(progressEvents, isNotEmpty);
      expect(progressEvents.last.receivedBytes, fakeApkBytes.length);
      expect(progressEvents.last.percent, 100);
    });

    test('rejects HTML page disguised as APK and deletes bad file', () async {
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final manifest = UpdateManifest(
        versionCode: 3,
        versionName: '1.2.0',
        apkUrl: '$baseUrl/html-error.apk',
      );

      await expectLater(
        service.downloadApk(
          manifest: manifest,
          supportedAbis: const <String>['armeabi-v7a'],
          onProgress: (_) {},
        ),
        throwsA(isA<UpdateException>()),
      );
      expect(
        tempDir.listSync().where((e) => e.path.endsWith('.apk')),
        isEmpty,
      );
    });

    test('rejects mismatched SHA-256 checksum and cleans up file', () async {
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final manifest = UpdateManifest(
        versionCode: 3,
        versionName: '1.2.0',
        arm64ApkUrl: '$baseUrl/app-arm64.apk',
        arm64Sha256: '0000000000000000000000000000000000000000000000000000000000000000',
      );

      await expectLater(
        service.downloadApk(
          manifest: manifest,
          supportedAbis: const <String>['arm64-v8a'],
          onProgress: (_) {},
        ),
        throwsA(isA<UpdateException>()),
      );
      expect(
        tempDir.listSync().where((e) => e.path.endsWith('.apk')),
        isEmpty,
      );
    });

    test('supports cancellation during download', () async {
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final manifest = UpdateManifest(
        versionCode: 3,
        versionName: '1.2.0',
        arm64ApkUrl: '$baseUrl/app-arm64.apk',
      );

      await expectLater(
        service.downloadApk(
          manifest: manifest,
          supportedAbis: const <String>['arm64-v8a'],
          onProgress: (_) {},
          isCancelled: () => true,
        ),
        throwsA(isA<UpdateDownloadCancelledException>()),
      );
      expect(
        tempDir.listSync().where((e) => e.path.endsWith('.apk')),
        isEmpty,
      );
    });
  });
}
