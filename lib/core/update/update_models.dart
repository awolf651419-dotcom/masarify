/// Fallback installed version used when native package info is unavailable
/// (for example in unit or widget tests).
const String kFallbackVersionName = '1.2.1';
const int kFallbackVersionCode = 4;

/// Default public OTA manifest URL pointing to `version.json` on `main`.
const String kDefaultUpdateManifestUrl =
    'https://raw.githubusercontent.com/awolf651419-dotcom/masarify/main/version.json';

/// Legacy Releases API endpoint automatically migrated to
/// [kDefaultUpdateManifestUrl].
const String kLegacyUpdateManifestUrl =
    'https://api.github.com/repos/awolf651419-dotcom/masarify/releases/latest';

/// Resolves the effective OTA manifest URL, migrating empty or legacy stored
/// values to [kDefaultUpdateManifestUrl].
String resolveEffectiveUpdateManifestUrl(String? rawUrl) {
  final trimmed = rawUrl?.trim() ?? '';
  if (trimmed.isEmpty || trimmed == kLegacyUpdateManifestUrl) {
    return kDefaultUpdateManifestUrl;
  }
  return trimmed;
}

/// Installed app metadata returned from Android `PackageManager`.
class InstalledAppInfo {
  const InstalledAppInfo({
    required this.versionName,
    required this.versionCode,
    this.supportedAbis = const <String>[],
  });

  final String versionName;
  final int versionCode;
  final List<String> supportedAbis;

  String get displayVersion => 'v$versionName ($versionCode)';

  static const InstalledAppInfo fallback = InstalledAppInfo(
    versionName: kFallbackVersionName,
    versionCode: kFallbackVersionCode,
    supportedAbis: <String>['arm64-v8a'],
  );
}

/// Update manifest parsed either from a custom `version.json` file or directly
/// from the GitHub Releases API (`.../releases/latest`).
class UpdateManifest {
  const UpdateManifest({
    required this.versionCode,
    required this.versionName,
    this.apkUrl = '',
    this.arm64ApkUrl = '',
    this.universalApkUrl = '',
    this.sha256,
    this.arm64Sha256,
    this.releaseNotes = '',
    this.mandatory = false,
    this.publishedAt,
  });

  final int versionCode;
  final String versionName;
  final String apkUrl;
  final String arm64ApkUrl;
  final String universalApkUrl;
  final String? sha256;
  final String? arm64Sha256;
  final String releaseNotes;
  final bool mandatory;
  final DateTime? publishedAt;

  /// Parses either a standard Masarify `version.json` payload or a GitHub
  /// Releases API JSON object (`tag_name` + `assets`).
  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('tag_name') && json['assets'] is List) {
      return _fromGitHubReleaseJson(json);
    }

    final versionName = _cleanVersionName(
      (json['versionName'] ?? json['version'] ?? '').toString(),
    );
    if (versionName.isEmpty) {
      throw const FormatException('ملف التحديث لا يحتوي على رقم الإصدار');
    }

    final rawCode = json['versionCode'];
    final versionCode = rawCode is num
        ? rawCode.toInt()
        : int.tryParse(rawCode?.toString() ?? '') ?? 0;

    return UpdateManifest(
      versionCode: versionCode,
      versionName: versionName,
      apkUrl: (json['apkUrl'] as String?)?.trim() ?? '',
      arm64ApkUrl: (json['arm64ApkUrl'] as String?)?.trim() ?? '',
      universalApkUrl: (json['universalApkUrl'] as String?)?.trim() ?? '',
      sha256: _normalizeHash(json['sha256'] as String?),
      arm64Sha256: _normalizeHash(json['arm64Sha256'] as String?),
      releaseNotes: (json['releaseNotes'] as String?)?.trim() ?? '',
      mandatory: json['mandatory'] == true,
      publishedAt: DateTime.tryParse((json['publishedAt'] as String?) ?? ''),
    );
  }

  static UpdateManifest _fromGitHubReleaseJson(Map<String, dynamic> json) {
    final rawTag = (json['tag_name'] as String?)?.trim() ?? '';
    final strippedTag = rawTag.replaceFirst(RegExp(r'^[vV]'), '').trim();
    var versionName = strippedTag;
    var versionCode = 0;

    final plusIndex = strippedTag.indexOf('+');
    if (plusIndex != -1) {
      versionName = strippedTag.substring(0, plusIndex).trim();
      versionCode =
          int.tryParse(strippedTag.substring(plusIndex + 1).trim()) ?? 0;
    }

    if (versionName.isEmpty) {
      throw const FormatException('إصدار GitHub لا يحتوي على tag_name صالح');
    }

    final assets = (json['assets'] as List).whereType<Map<String, dynamic>>();
    var arm64Url = '';
    var universalUrl = '';
    var fallbackApkUrl = '';

    for (final asset in assets) {
      final name = ((asset['name'] as String?) ?? '').toLowerCase();
      final url = ((asset['browser_download_url'] as String?) ?? '').trim();
      if (!name.endsWith('.apk') || url.isEmpty) continue;
      if (name.contains('arm64')) {
        arm64Url = url;
      } else if (name.contains('universal') ||
          name.contains('release') ||
          !name.contains('x86') && !name.contains('armeabi')) {
        if (universalUrl.isEmpty) {
          universalUrl = url;
        }
      }
      if (fallbackApkUrl.isEmpty) {
        fallbackApkUrl = url;
      }
    }

    return UpdateManifest(
      versionCode: versionCode,
      versionName: versionName,
      apkUrl: fallbackApkUrl,
      arm64ApkUrl: arm64Url,
      universalApkUrl: universalUrl.isNotEmpty ? universalUrl : fallbackApkUrl,
      releaseNotes: ((json['body'] as String?) ?? '').trim(),
      mandatory: false,
      publishedAt: DateTime.tryParse((json['published_at'] as String?) ?? ''),
    );
  }

  /// Returns `true` when this manifest describes a newer release than [installed].
  bool isNewerThan(InstalledAppInfo installed) {
    final remoteSemver = _parseSemver(versionName);
    final localSemver = _parseSemver(installed.versionName);

    if (remoteSemver != null && localSemver != null) {
      for (var i = 0; i < 3; i++) {
        if (remoteSemver[i] > localSemver[i]) return true;
        if (remoteSemver[i] < localSemver[i]) return false;
      }
    }

    if (versionCode <= 0) return false;

    var normalizedInstalledCode = installed.versionCode;
    // Handle older split-ABI APKs built without force-version-code-ignoring-abi
    // (where Flutter adds 1000 * ABI_VERSION, e.g. 2001 instead of 1).
    if (normalizedInstalledCode >= 1000 && versionCode < 1000) {
      normalizedInstalledCode = normalizedInstalledCode % 1000;
    }
    return versionCode > normalizedInstalledCode;
  }

  /// Selects the best APK download URL and matching SHA-256 digest for the device.
  ({String url, String? expectedSha256}) selectBestApk(
    List<String> supportedAbis,
  ) {
    final prefersArm64 = supportedAbis.contains('arm64-v8a');
    if (prefersArm64 && arm64ApkUrl.trim().isNotEmpty) {
      return (
        url: normalizeDownloadUrl(arm64ApkUrl),
        expectedSha256: arm64Sha256,
      );
    }

    if (universalApkUrl.trim().isNotEmpty) {
      return (
        url: normalizeDownloadUrl(universalApkUrl),
        expectedSha256: sha256,
      );
    }

    if (apkUrl.trim().isNotEmpty) {
      return (
        url: normalizeDownloadUrl(apkUrl),
        expectedSha256: sha256,
      );
    }

    if (arm64ApkUrl.trim().isNotEmpty) {
      return (
        url: normalizeDownloadUrl(arm64ApkUrl),
        expectedSha256: arm64Sha256,
      );
    }

    return (url: '', expectedSha256: null);
  }

  /// Normalizes Google Drive share links into direct download endpoints.
  static String normalizeDownloadUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return trimmed;

    final host = uri.host.toLowerCase();
    if (host == 'drive.google.com') {
      final fileMatch = RegExp(r'/file/d/([^/]+)').firstMatch(uri.path);
      final id = fileMatch?.group(1) ?? uri.queryParameters['id'];
      if (id != null && id.isNotEmpty) {
        return 'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t';
      }
    }

    return trimmed;
  }

  static String _cleanVersionName(String raw) {
    var cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final plusIndex = cleaned.indexOf('+');
    if (plusIndex != -1) {
      cleaned = cleaned.substring(0, plusIndex).trim();
    }
    return cleaned;
  }

  static String? _normalizeHash(String? raw) {
    final cleaned = raw?.trim().toLowerCase();
    if (cleaned == null || cleaned.isEmpty) return null;
    if (cleaned.startsWith('sha256:')) {
      return cleaned.substring(7).trim();
    }
    return cleaned;
  }

  static List<int>? _parseSemver(String raw) {
    final cleaned = _cleanVersionName(raw);
    final match = RegExp(r'^(\d+)\.(\d+)(?:\.(\d+))?').firstMatch(cleaned);
    if (match == null) return null;
    return <int>[
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3) ?? '0'),
    ];
  }
}

/// Outcome status of checking a remote manifest for app updates.
enum UpdateCheckStatus {
  updateAvailable,
  upToDate,
  notConfigured,
  error,
}

/// Result returned from `AppUpdateService.checkForUpdate`.
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    required this.installedInfo,
    this.manifest,
    this.errorMessage,
  });

  final UpdateCheckStatus status;
  final InstalledAppInfo installedInfo;
  final UpdateManifest? manifest;
  final String? errorMessage;

  bool get hasUpdate =>
      status == UpdateCheckStatus.updateAvailable && manifest != null;
}

/// Progress snapshot emitted while streaming an update APK download.
class DownloadProgress {
  const DownloadProgress({
    required this.receivedBytes,
    this.totalBytes,
  });

  final int receivedBytes;
  final int? totalBytes;

  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0.0, 1.0);
  }

  int? get percent {
    final f = fraction;
    if (f == null) return null;
    return (f * 100).round().clamp(0, 100);
  }
}
