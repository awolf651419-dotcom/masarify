import 'package:flutter/foundation.dart';
import 'package:masarify/core/update/app_update_service.dart';
import 'package:masarify/core/update/update_models.dart';

/// UI lifecycle state for the in-app APK updater.
enum UpdateFlowStatus {
  idle,
  checking,
  updateAvailable,
  downloading,
  needsPermission,
  readyToInstall,
  upToDate,
  error,
}

/// Manages version checks, streaming APK downloads, unknown-sources permission
/// handling, and triggering native installation while keeping local data safe.
class UpdateProvider extends ChangeNotifier {
  UpdateProvider({AppUpdateService? service})
      : _service = service ?? AppUpdateService();

  final AppUpdateService _service;

  InstalledAppInfo? _installedInfo;
  UpdateFlowStatus _status = UpdateFlowStatus.idle;
  UpdateManifest? _availableUpdate;
  DownloadProgress? _progress;
  String? _downloadedApkPath;
  String? _errorMessage;
  bool _hasRunAutoCheck = false;
  bool _cancelRequested = false;

  InstalledAppInfo? get installedInfo => _installedInfo;
  UpdateFlowStatus get status => _status;
  UpdateManifest? get availableUpdate => _availableUpdate;
  DownloadProgress? get progress => _progress;
  String? get downloadedApkPath => _downloadedApkPath;
  String? get errorMessage => _errorMessage;
  bool get hasRunAutoCheck => _hasRunAutoCheck;

  bool get isChecking => _status == UpdateFlowStatus.checking;
  bool get isDownloading => _status == UpdateFlowStatus.downloading;

  Future<void> loadInstalledInfo() async {
    _installedInfo = await _service.getInstalledInfo();
    notifyListeners();
  }

  /// Checks [manifestUrl] for a newer release.
  ///
  /// When [silent] is `true`, startup checks avoid surfacing error states or
  /// interrupting the user when offline / already up to date.
  Future<UpdateCheckResult> checkForUpdates(
    String manifestUrl, {
    bool silent = false,
  }) async {
    if (silent) {
      _hasRunAutoCheck = true;
    }

    if (!silent) {
      _status = UpdateFlowStatus.checking;
      _errorMessage = null;
      notifyListeners();
    }

    final result = await _service.checkForUpdate(manifestUrl);
    _installedInfo = result.installedInfo;

    switch (result.status) {
      case UpdateCheckStatus.updateAvailable:
        _availableUpdate = result.manifest;
        _downloadedApkPath = null;
        _progress = null;
        _errorMessage = null;
        _status = UpdateFlowStatus.updateAvailable;
        notifyListeners();
        break;

      case UpdateCheckStatus.upToDate:
        if (!silent) {
          _status = UpdateFlowStatus.upToDate;
          _errorMessage = null;
          notifyListeners();
        } else {
          _status = UpdateFlowStatus.idle;
        }
        break;

      case UpdateCheckStatus.notConfigured:
        if (!silent) {
          _status = UpdateFlowStatus.idle;
          _errorMessage = 'أضف رابط ملف التحديث أولاً من الإعدادات';
          notifyListeners();
        }
        break;

      case UpdateCheckStatus.error:
        if (!silent) {
          _status = UpdateFlowStatus.error;
          _errorMessage = result.errorMessage;
          notifyListeners();
        }
        break;
    }

    return result;
  }

  /// Streams the APK download, verifies integrity, checks Android unknown-sources
  /// permission, and opens the system installer.
  Future<void> startDownloadAndInstall() async {
    final manifest = _availableUpdate;
    if (manifest == null || isDownloading) return;

    _cancelRequested = false;
    _errorMessage = null;
    _progress = const DownloadProgress(receivedBytes: 0);
    _status = UpdateFlowStatus.downloading;
    notifyListeners();

    try {
      final info = _installedInfo ?? await _service.getInstalledInfo();
      _installedInfo = info;

      final apkPath = await _service.downloadApk(
        manifest: manifest,
        supportedAbis: info.supportedAbis,
        isCancelled: () => _cancelRequested,
        onProgress: (nextProgress) {
          _progress = nextProgress;
          notifyListeners();
        },
      );

      _downloadedApkPath = apkPath;
      await _proceedToInstall(apkPath);
    } on UpdateDownloadCancelledException {
      _progress = null;
      _status = UpdateFlowStatus.updateAvailable;
      notifyListeners();
    } on UpdateException catch (e) {
      _errorMessage = e.message;
      _status = UpdateFlowStatus.error;
      notifyListeners();
    } catch (_) {
      _errorMessage = 'حدث خطأ غير متوقع أثناء تحميل التحديث';
      _status = UpdateFlowStatus.error;
      notifyListeners();
    }
  }

  /// Cancels the currently active download.
  void cancelDownload() {
    _cancelRequested = true;
  }

  /// Re-checks install permission and launches the Android package installer
  /// for the already downloaded APK (or restarts download if missing).
  Future<void> retryInstall() async {
    final path = _downloadedApkPath;
    if (path == null || path.isEmpty) {
      await startDownloadAndInstall();
      return;
    }
    _errorMessage = null;
    await _proceedToInstall(path);
  }

  /// Opens Android's "Install unknown apps" settings page for Masarify.
  Future<void> openPermissionSettings() async {
    try {
      await _service.openUnknownSourcesSettings();
    } catch (_) {
      _errorMessage = 'تعذر فتح إعدادات السماح بالتثبيت';
      notifyListeners();
    }
  }

  void resetError() {
    _errorMessage = null;
    if (_availableUpdate != null) {
      _status = _downloadedApkPath != null
          ? UpdateFlowStatus.readyToInstall
          : UpdateFlowStatus.updateAvailable;
    } else {
      _status = UpdateFlowStatus.idle;
    }
    notifyListeners();
  }

  Future<void> _proceedToInstall(String apkPath) async {
    final canInstall = await _service.canRequestPackageInstalls();
    if (!canInstall) {
      _status = UpdateFlowStatus.needsPermission;
      notifyListeners();
      return;
    }

    _status = UpdateFlowStatus.readyToInstall;
    notifyListeners();

    try {
      await _service.installApk(apkPath);
    } catch (_) {
      _errorMessage = 'تعذر فتح مثبّت أندرويد، حاول مرة أخرى';
      _status = UpdateFlowStatus.error;
      notifyListeners();
    }
  }
}
