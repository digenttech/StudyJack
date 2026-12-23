import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/env.dart';
import '../models/update_info.dart';

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);

  @override
  String toString() => message;
}

typedef DownloadProgressCallback = void Function(int receivedBytes, int totalBytes);
typedef InstallerLauncher = Future<void> Function(File installerFile, List<String> args);
typedef VoidCallback = void Function();

/// Cross-platform StudyJack auto-updater (Android phone `.apk` + Windows desktop `.exe`):
/// - Checks live server `.env` endpoint (`/api/v1/public/app-update?platform=...`) with
///   optional fallback to hosted `latest.json` manifest
/// - Enforces HTTPS + trusted host allowlist on every request AND redirect hop
/// - Validates semantic version, file size, and SHA-256 checksum (mandatory on Windows EXE,
///   verified on Android APK whenever provided)
/// - Downloads to an isolated cache/temp folder with `.part` staging and atomic rename
/// - On Android: launches native package installer via FileProvider MethodChannel
/// - On Windows: launches Inno Setup installer silently and restarts StudyJack
class UpdateService {
  static const MethodChannel _androidUpdaterChannel =
      MethodChannel('com.studyjack.app/updater');

  final String serverUpdateUrl;
  final String manifestUrl;
  final List<String> allowedHosts;
  final bool allowLocalUpdateTest;
  final http.Client _client;
  final bool _ownsClient;
  final Future<Directory> Function()? _downloadDirProvider;
  final InstallerLauncher? _installerLauncher;

  static const int maxRedirects = 5;
  static const List<String> safeSilentInstallerArgs = [
    '/VERYSILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
    '/CLOSEAPPLICATIONS',
    '/RELAUNCH=1',
  ];

  bool _cancelRequested = false;

  UpdateService({
    String? serverUpdateUrl,
    String? manifestUrl,
    List<String>? allowedHosts,
    bool? allowLocalUpdateTest,
    http.Client? client,
    Future<Directory> Function()? downloadDirProvider,
    InstallerLauncher? installerLauncher,
  })  : serverUpdateUrl = (serverUpdateUrl ??
                // If caller explicitly passed a custom manifestUrl (e.g. tests), don't hit default live server.
                (manifestUrl != null ? '' : AppEnv.serverUpdateUrl))
            .trim(),
        manifestUrl = (manifestUrl ?? AppEnv.updateManifestUrl).trim(),
        allowedHosts = (allowedHosts ?? AppEnv.updateAllowedHosts)
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList(),
        allowLocalUpdateTest = allowLocalUpdateTest ?? AppEnv.allowLocalUpdateTest,
        _client = client ?? http.Client(),
        _ownsClient = client == null,
        _downloadDirProvider = downloadDirProvider,
        _installerLauncher = installerLauncher;

  bool get isConfigured => serverUpdateUrl.isNotEmpty || manifestUrl.isNotEmpty;

  void cancelDownload() {
    _cancelRequested = true;
  }

  /// Validates that [uri] uses HTTPS (or localhost when [allowLocalUpdateTest] is true)
  /// and resolves to a host on [allowedHosts].
  bool isTrustedUrl(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;

    final isLocalHost = host == '127.0.0.1' || host == 'localhost';
    if (uri.scheme == 'http') {
      return allowLocalUpdateTest && isLocalHost;
    }
    if (uri.scheme != 'https') return false;

    if (allowLocalUpdateTest && isLocalHost) return true;

    for (final allowed in allowedHosts) {
      if (host == allowed || host.endsWith('.$allowed')) {
        return true;
      }
    }
    return false;
  }

  /// Sends a GET request while validating every redirect hop against [isTrustedUrl].
  Future<http.StreamedResponse> _sendTrustedGet(
    Uri initialUri, {
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    var current = initialUri;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      if (!isTrustedUrl(current)) {
        throw UpdateException(
          'Blocked untrusted update URL: ${current.scheme}://${current.host}',
        );
      }
      final req = http.Request('GET', current)
        ..followRedirects = false
        ..headers.addAll({
          'User-Agent': 'StudyJack-Updater/2.0',
          ...?headers,
        });

      final res = await _client.send(req).timeout(timeout);
      if (res.statusCode >= 300 && res.statusCode < 400) {
        final location = res.headers['location'];
        await res.stream.drain<void>();
        if (location == null || location.isEmpty) {
          throw const UpdateException(
            'Update server returned a redirect without a Location header.',
          );
        }
        current = current.resolve(location);
        continue;
      }
      return res;
    }
    throw const UpdateException('Too many redirects while contacting update server.');
  }

  Future<Map<String, dynamic>> _fetchJson(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !isTrustedUrl(uri)) {
      throw const UpdateException(
        'Update manifest URL is invalid or not from a trusted HTTPS host.',
      );
    }

    final res = await _sendTrustedGet(
      uri,
      headers: {
        'Accept': 'application/json',
        'Cache-Control': 'no-cache',
        'Pragma': 'no-cache',
      },
      timeout: const Duration(seconds: 20),
    );
    final body = await res.stream.bytesToString().timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw UpdateException('Unable to check for updates (HTTP ${res.statusCode}).');
    }

    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Update manifest must be a JSON object.');
    }
    return decoded;
  }

  Future<UpdateCheckResult> checkForUpdates({
    required String currentVersion,
    required int currentBuild,
  }) async {
    if (!isConfigured) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.disabled,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        message: 'Auto-update feed URL is not configured in this build.',
      );
    }

    int? serverInterval;

    // 1. Primary source: live server `.env` endpoint
    if (serverUpdateUrl.isNotEmpty) {
      try {
        final decoded = await _fetchJson(serverUpdateUrl);
        final rawInterval = decoded['checkIntervalSeconds'];
        final parsedInterval = rawInterval is int
            ? rawInterval
            : int.tryParse(rawInterval?.toString() ?? '');
        if (parsedInterval != null && parsedInterval > 0) {
          serverInterval = parsedInterval.clamp(30, 86400);
        }

        final configured = decoded['configured'] != false &&
            (decoded['downloadUrl'] ?? '').toString().trim().isNotEmpty;

        if (configured) {
          return _evaluateManifest(
            decoded,
            currentVersion: currentVersion,
            currentBuild: currentBuild,
            requireChecksum: false,
            checkIntervalSeconds: serverInterval,
          );
        }

        // Fallback manifest URL from server `.env` or build-time define
        final fallback = (decoded['fallbackManifestUrl'] ?? '').toString().trim();
        final nextManifestUrl = fallback.isNotEmpty ? fallback : manifestUrl;
        if (nextManifestUrl.isEmpty) {
          return UpdateCheckResult(
            status: UpdateCheckStatus.disabled,
            currentVersion: currentVersion,
            currentBuild: currentBuild,
            checkIntervalSeconds: serverInterval,
            message: 'Update download URL is not configured in server .env yet.',
          );
        }
        final fallbackJson = await _fetchJson(nextManifestUrl);
        return _evaluateManifest(
          fallbackJson,
          currentVersion: currentVersion,
          currentBuild: currentBuild,
          requireChecksum: true,
          checkIntervalSeconds: serverInterval,
        );
      } catch (e) {
        // Fall through to build-time manifestUrl if configured
        if (manifestUrl.isEmpty) {
          return _errorResult(e, currentVersion, currentBuild, serverInterval);
        }
      }
    }

    // 2. Direct manifest URL (GitHub Releases latest.json or local HTTP test)
    try {
      final decoded = await _fetchJson(manifestUrl);
      return _evaluateManifest(
        decoded,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        requireChecksum: true,
        checkIntervalSeconds: serverInterval,
      );
    } catch (e) {
      return _errorResult(e, currentVersion, currentBuild, serverInterval);
    }
  }

  UpdateCheckResult _evaluateManifest(
    Map<String, dynamic> decoded, {
    required String currentVersion,
    required int currentBuild,
    required bool requireChecksum,
    int? checkIntervalSeconds,
  }) {
    final manifest = UpdateManifest.fromJson(
      decoded,
      requireChecksum: requireChecksum,
    );
    final downloadUri = Uri.parse(manifest.downloadUrl);
    if (!isTrustedUrl(downloadUri)) {
      throw UpdateException(
        'Installer URL host "${downloadUri.host}" is not in the trusted allowlist.',
      );
    }

    if (!manifest.isNewerThan(currentVersion, currentBuild)) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        checkIntervalSeconds: checkIntervalSeconds ?? manifest.checkIntervalSeconds,
        message: 'StudyJack is up to date (v$currentVersion).',
      );
    }

    return UpdateCheckResult(
      status: UpdateCheckStatus.updateAvailable,
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      manifest: manifest,
      isMandatory: manifest.isMandatoryFor(currentVersion),
      checkIntervalSeconds: checkIntervalSeconds ?? manifest.checkIntervalSeconds,
    );
  }

  UpdateCheckResult _errorResult(
    Object e,
    String currentVersion,
    int currentBuild,
    int? checkIntervalSeconds,
  ) {
    final msg = e is UpdateException
        ? e.message
        : e is FormatException
            ? 'Invalid update manifest: ${e.message}'
            : 'Could not reach update server. Check your internet connection.';
    return UpdateCheckResult(
      status: UpdateCheckStatus.error,
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      checkIntervalSeconds: checkIntervalSeconds,
      message: msg,
    );
  }

  Future<Directory> _resolveUpdateDir() async {
    final base = _downloadDirProvider != null
        ? await _downloadDirProvider()
        : await getTemporaryDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}StudyJack_Updates');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Computes lowercase hex SHA-256 of [file] using streaming IO.
  static Future<String> computeFileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase();
  }

  /// Downloads, verifies size & SHA-256 (when present), and returns the verified package [File].
  Future<File> downloadAndVerify(
    UpdateManifest manifest, {
    DownloadProgressCallback? onProgress,
    VoidCallback? onVerifying,
  }) async {
    _cancelRequested = false;
    final downloadUri = Uri.parse(manifest.downloadUrl);
    if (!isTrustedUrl(downloadUri)) {
      throw UpdateException(
        'Blocked download from untrusted host: ${downloadUri.host}',
      );
    }

    final dir = await _resolveUpdateDir();
    final safeVersion = manifest.version.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final fileName = manifest.isAndroid
        ? 'StudyJack_$safeVersion.apk'
        : 'StudyJack_Setup_$safeVersion.exe';
    final finalFile = File('${dir.path}${Platform.pathSeparator}$fileName');
    final partFile = File('${finalFile.path}.part');

    // Reuse an already-downloaded file only if its size & SHA-256 match 100%.
    if (await finalFile.exists()) {
      final existingSize = await finalFile.length();
      final sizeOk = manifest.fileSize <= 0 || existingSize == manifest.fileSize;
      if (sizeOk && manifest.hasChecksum) {
        final existingHash = await computeFileSha256(finalFile);
        if (existingHash == manifest.sha256.toLowerCase()) {
          onProgress?.call(existingSize, existingSize);
          return finalFile;
        }
      }
      await _safeDelete(finalFile);
    }

    await _safeDelete(partFile);

    final res = await _sendTrustedGet(
      downloadUri,
      timeout: const Duration(minutes: 5),
    );
    if (res.statusCode != 200) {
      await res.stream.drain<void>();
      throw UpdateException('Download failed (HTTP ${res.statusCode}).');
    }

    final expectedTotal = manifest.fileSize > 0
        ? manifest.fileSize
        : (res.contentLength ?? 0);

    final sink = partFile.openWrite(mode: FileMode.writeOnly);
    var received = 0;

    try {
      await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
        if (_cancelRequested) {
          throw const UpdateException('Download cancelled.');
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, expectedTotal);
      }
      await sink.flush();
    } catch (e) {
      await sink.close();
      await _safeDelete(partFile);
      if (e is UpdateException) rethrow;
      throw UpdateException('Download interrupted: $e');
    }
    await sink.close();

    if (received <= 0) {
      await _safeDelete(partFile);
      throw const UpdateException('Downloaded file is empty. Please try again.');
    }

    if (manifest.fileSize > 0 && received != manifest.fileSize) {
      await _safeDelete(partFile);
      throw UpdateException(
        'Downloaded file size mismatch (expected ${manifest.fileSize} bytes, got $received bytes).',
      );
    }

    if (manifest.hasChecksum) {
      onVerifying?.call();
      final actualSha = await computeFileSha256(partFile);
      if (actualSha != manifest.sha256.toLowerCase()) {
        await _safeDelete(partFile);
        throw const UpdateException(
          'Security check failed: SHA-256 checksum does not match the release manifest. The download was deleted.',
        );
      }
    }

    if (await finalFile.exists()) {
      await _safeDelete(finalFile);
    }
    return partFile.rename(finalFile.path);
  }

  /// Launches the verified Android APK via native FileProvider MethodChannel.
  Future<UpdateInstallStatus> launchAndroidInstaller(File apkFile) async {
    if (!await apkFile.exists()) {
      throw const UpdateException('Downloaded APK file is missing. Please download again.');
    }
    if (!Platform.isAndroid) {
      throw const UpdateException('APK installation is only supported on Android phones.');
    }
    try {
      final result = await _androidUpdaterChannel.invokeMethod<String>(
        'installApk',
        {'path': apkFile.path},
      );
      if (result == 'PERMISSION_REQUIRED') {
        return UpdateInstallStatus.permissionRequired;
      }
      return UpdateInstallStatus.started;
    } on PlatformException catch (e) {
      throw UpdateException(e.message ?? 'Could not launch Android installer.');
    }
  }

  /// Opens Android's "Install unknown apps" permission screen for StudyJack.
  Future<void> openUnknownAppSourcesSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _androidUpdaterChannel.invokeMethod<bool>('openUnknownAppSourcesSettings');
    } catch (_) {
      // Ignore if device restricts deep-link.
    }
  }

  /// Opens the download URL in the system browser as a fallback.
  Future<void> openDownloadInBrowser(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !isTrustedUrl(uri)) {
      throw const UpdateException('Blocked untrusted download URL.');
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) {
      throw const UpdateException('Could not open browser for download.');
    }
  }

  /// Launches the verified Windows Inno Setup installer with fixed safe arguments.
  /// If [exitApp] is true, exits the running process after spawn so locked files can be updated.
  Future<void> launchInstallerAndRestart(
    File installerFile, {
    bool exitApp = true,
    Future<void> Function()? onBeforeExit,
  }) async {
    if (!await installerFile.exists()) {
      throw const UpdateException('Verified installer file is missing. Please download again.');
    }

    if (_installerLauncher != null) {
      await _installerLauncher(installerFile, safeSilentInstallerArgs);
      if (onBeforeExit != null) await onBeforeExit();
      return;
    }

    if (!Platform.isWindows) {
      throw const UpdateException('Automatic installer launch is supported on Windows desktop.');
    }

    await Process.start(
      installerFile.path,
      safeSilentInstallerArgs,
      mode: ProcessStartMode.detached,
    );

    if (onBeforeExit != null) await onBeforeExit();
    if (exitApp) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      exit(0);
    }
  }

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Ignore cleanup failures for locked temp files.
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
