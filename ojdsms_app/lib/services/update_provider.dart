import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/env.dart';
import '../models/update_info.dart';
import 'update_service.dart';

enum UpdateState {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  readyToInstall,
  installing,
  error,
}

class UpdateProvider extends ChangeNotifier {
  static const _skippedVersionKey = 'ojdsms_update_skipped_version';
  static const _snoozeUntilKey = 'ojdsms_update_snooze_until_ms';

  final UpdateService _service;

  UpdateState _state = UpdateState.idle;
  String _currentVersion = AppEnv.appVersionOverride.isNotEmpty
      ? AppEnv.appVersionOverride
      : '1.0.0';
  int _currentBuild = int.tryParse(AppEnv.appBuildOverride) ?? 1;
  bool _versionLoaded = false;

  UpdateManifest? _manifest;
  bool _isMandatory = false;
  bool _bannerDismissed = false;
  String? _statusMessage;
  String? _errorMessage;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  File? _verifiedInstaller;
  bool _dialogShownForCurrentVersion = false;

  UpdateProvider({UpdateService? service}) : _service = service ?? UpdateService();

  UpdateState get state => _state;
  String get currentVersion => _currentVersion;
  int get currentBuild => _currentBuild;
  String get versionLabel => 'v$_currentVersion+$_currentBuild';
  UpdateManifest? get manifest => _manifest;
  bool get isMandatory => _isMandatory;
  bool get isConfigured => _service.isConfigured;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  int get receivedBytes => _receivedBytes;
  int get totalBytes => _totalBytes;
  File? get verifiedInstaller => _verifiedInstaller;
  bool get dialogShownForCurrentVersion => _dialogShownForCurrentVersion;

  double? get downloadProgress {
    if (_totalBytes <= 0) return null;
    return (_receivedBytes / _totalBytes).clamp(0.0, 1.0);
  }

  bool get isMandatoryUpdateRequired =>
      _manifest != null && _isMandatory && !kIsWeb && Platform.isWindows;

  bool get shouldShowOptionalBanner =>
      _manifest != null &&
      !_isMandatory &&
      !_bannerDismissed &&
      (_state == UpdateState.available ||
          _state == UpdateState.downloading ||
          _state == UpdateState.verifying ||
          _state == UpdateState.readyToInstall);

  void markDialogShown() {
    _dialogShownForCurrentVersion = true;
  }

  Future<void> _ensureVersionLoaded() async {
    if (_versionLoaded) return;
    _versionLoaded = true;
    if (AppEnv.appVersionOverride.isNotEmpty) {
      _currentVersion = AppEnv.appVersionOverride;
      _currentBuild = int.tryParse(AppEnv.appBuildOverride) ?? _currentBuild;
      return;
    }
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) {
        _currentVersion = info.version;
        _currentBuild = int.tryParse(info.buildNumber) ?? _currentBuild;
      }
    } catch (_) {
      // Keep default version when platform channel is unavailable (e.g. tests).
    }
  }

  Future<void> checkOnStartup() async {
    await _ensureVersionLoaded();
    notifyListeners();
    if (kIsWeb || !Platform.isWindows || !_service.isConfigured) {
      return;
    }
    await checkForUpdates(manual: false);
  }

  Future<UpdateCheckResult> checkForUpdates({bool manual = true}) async {
    await _ensureVersionLoaded();
    _state = UpdateState.checking;
    _errorMessage = null;
    _statusMessage = 'Checking for updates...';
    notifyListeners();

    final result = await _service.checkForUpdates(
      currentVersion: _currentVersion,
      currentBuild: _currentBuild,
    );

    if (result.status == UpdateCheckStatus.updateAvailable && result.manifest != null) {
      final next = result.manifest!;
      if (_manifest?.version != next.version) {
        _dialogShownForCurrentVersion = false;
        _verifiedInstaller = null;
      }
      _manifest = next;
      _isMandatory = result.isMandatory;
      _statusMessage = result.isMandatory
          ? 'A mandatory security update is required.'
          : 'Version ${next.version} is available.';

      if (!manual && !result.isMandatory) {
        final prefs = await SharedPreferences.getInstance();
        final skipped = prefs.getString(_skippedVersionKey);
        final snoozeUntil = prefs.getInt(_snoozeUntilKey) ?? 0;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        _bannerDismissed = (skipped == next.version) || (nowMs < snoozeUntil);
      } else {
        _bannerDismissed = false;
      }

      _state = UpdateState.available;
    } else if (result.status == UpdateCheckStatus.upToDate) {
      _manifest = null;
      _isMandatory = false;
      _state = UpdateState.upToDate;
      _statusMessage = result.message ?? 'You are using the latest version.';
    } else if (result.status == UpdateCheckStatus.disabled) {
      _state = UpdateState.idle;
      _statusMessage = result.message;
    } else {
      _state = UpdateState.error;
      _errorMessage = result.message ?? 'Unable to check for updates.';
      _statusMessage = _errorMessage;
    }

    notifyListeners();
    return result;
  }

  Future<void> snoozeFor24Hours() async {
    if (_isMandatory) return;
    _bannerDismissed = true;
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.now().add(const Duration(hours: 24)).millisecondsSinceEpoch;
    await prefs.setInt(_snoozeUntilKey, until);
    notifyListeners();
  }

  Future<void> skipCurrentVersion() async {
    if (_isMandatory || _manifest == null) return;
    _bannerDismissed = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skippedVersionKey, _manifest!.version);
    notifyListeners();
  }

  void cancelDownload() {
    _service.cancelDownload();
  }

  Future<void> downloadAndInstall({bool autoInstall = true}) async {
    final target = _manifest;
    if (target == null) return;

    _errorMessage = null;
    _receivedBytes = 0;
    _totalBytes = target.fileSize;
    _state = UpdateState.downloading;
    _statusMessage = 'Downloading OJD SMS ERP v${target.version}...';
    notifyListeners();

    try {
      final installer = _verifiedInstaller ??
          await _service.downloadAndVerify(
            target,
            onProgress: (received, total) {
              _receivedBytes = received;
              if (total > 0) _totalBytes = total;
              notifyListeners();
            },
            onVerifying: () {
              _state = UpdateState.verifying;
              _statusMessage = 'Verifying SHA-256 security checksum...';
              notifyListeners();
            },
          );

      _verifiedInstaller = installer;
      _state = UpdateState.readyToInstall;
      _statusMessage = 'Update verified and ready to install.';
      notifyListeners();

      if (autoInstall) {
        await installAndRestart();
      }
    } on UpdateException catch (e) {
      _state = UpdateState.error;
      _errorMessage = e.message;
      _statusMessage = e.message;
      notifyListeners();
    } catch (e) {
      _state = UpdateState.error;
      _errorMessage = 'Update failed: $e';
      _statusMessage = _errorMessage;
      notifyListeners();
    }
  }

  Future<void> installAndRestart() async {
    final installer = _verifiedInstaller;
    if (installer == null) {
      await downloadAndInstall(autoInstall: true);
      return;
    }

    _state = UpdateState.installing;
    _statusMessage = 'Launching installer and restarting OJD SMS ERP...';
    _errorMessage = null;
    notifyListeners();

    try {
      await _service.launchInstallerAndRestart(installer, exitApp: true);
    } on UpdateException catch (e) {
      _state = UpdateState.error;
      _errorMessage = e.message;
      _statusMessage = e.message;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}

