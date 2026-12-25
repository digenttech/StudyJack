import 'dart:async';
import 'package:http/http.dart' as http;
import '../config/env.dart';
import '../models/update_info.dart';

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);

  @override
  String toString() => message;
}

typedef DownloadProgressCallback = void Function(int receivedBytes, int totalBytes);
typedef VoidCallback = void Function();

/// Web stub for [UpdateService] — auto-updates are delivered automatically on web reloads.
class UpdateService {
  final String serverUpdateUrl;
  final String manifestUrl;
  final List<String> allowedHosts;
  final bool allowLocalUpdateTest;

  UpdateService({
    String? serverUpdateUrl,
    String? manifestUrl,
    List<String>? allowedHosts,
    bool? allowLocalUpdateTest,
    http.Client? client,
  })  : serverUpdateUrl = (serverUpdateUrl ?? '').trim(),
        manifestUrl = (manifestUrl ?? AppEnv.updateManifestUrl).trim(),
        allowedHosts = allowedHosts ?? const [],
        allowLocalUpdateTest = allowLocalUpdateTest ?? false;

  bool get isConfigured => false;

  void cancelDownload() {}

  bool isTrustedUrl(Uri uri) => uri.scheme == 'https';

  Future<UpdateCheckResult> checkForUpdates({
    required String currentVersion,
    required int currentBuild,
  }) async {
    return UpdateCheckResult(
      status: UpdateCheckStatus.upToDate,
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      message: 'Web app always runs the latest version.',
    );
  }

  Future<dynamic> downloadAndVerify(
    UpdateManifest manifest, {
    DownloadProgressCallback? onProgress,
    VoidCallback? onVerifying,
  }) async {
    throw const UpdateException('In-app installer downloads are only available on Android and Windows.');
  }

  Future<UpdateInstallStatus> launchAndroidInstaller(dynamic apkFile) async {
    throw const UpdateException('APK installation is only available on Android.');
  }

  Future<void> openUnknownAppSourcesSettings() async {}

  Future<void> openDownloadInBrowser(String url) async {}

  Future<void> launchInstallerAndRestart(
    dynamic installerFile, {
    bool exitApp = true,
    Future<void> Function()? onBeforeExit,
  }) async {
    throw const UpdateException('Desktop installer launch is only available on Windows.');
  }

  void dispose() {}
}

