import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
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

/// Secure Windows desktop auto-updater:
/// - Enforces HTTPS + trusted host allowlist on every request AND redirect hop
/// - Validates semantic version, file size, and SHA-256 checksum (streaming)
/// - Downloads to an isolated temp directory with `.part` staging and atomic rename
/// - Launches the Inno Setup installer with fixed safe silent-relaunch arguments
/// - Never accepts arbitrary shell commands from remote manifests
class UpdateService {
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
    String? manifestUrl,
    List<String>? allowedHosts,
    bool? allowLocalUpdateTest,
    http.Client? client,
    Future<Directory> Function()? downloadDirProvider,
    InstallerLauncher? installerLauncher,
  })  : manifestUrl = (manifestUrl ?? AppEnv.updateManifestUrl).trim(),
        allowedHosts = (allowedHosts ?? AppEnv.updateAllowedHosts)
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList(),
        allowLocalUpdateTest = allowLocalUpdateTest ?? AppEnv.allowLocalUpdateTest,
        _client = client ?? http.Client(),
        _ownsClient = client == null,
        _downloadDirProvider = downloadDirProvider,
        _installerLauncher = installerLauncher;

  bool get isConfigured => manifestUrl.isNotEmpty;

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
          'User-Agent': 'OJD-SMS-ERP-Updater/1.0',
          ...?headers,
        });

      final res = await _client.send(req).timeout(timeout);
      if (res.statusCode >= 300 && res.statusCode < 400) {
        final location = res.headers['location'];
        // Drain redirect body so socket is reusable.
        await res.stream.drain<void>();
        if (location == null || location.isEmpty) {
          throw const UpdateException('Update server returned a redirect without a Location header.');
        }
        current = current.resolve(location);
        continue;
      }
      return res;
    }
    throw const UpdateException('Too many redirects while contacting update server.');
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

    final uri = Uri.tryParse(manifestUrl);
    if (uri == null || !isTrustedUrl(uri)) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        message: 'Update manifest URL is invalid or not from a trusted HTTPS host.',
      );
    }

    try {
      final res = await _sendTrustedGet(
        uri,
        headers: {'Accept': 'application/json', 'Cache-Control': 'no-cache'},
        timeout: const Duration(seconds: 20),
      );
      final body = await res.stream.bytesToString().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          currentBuild: currentBuild,
          message: 'Unable to check for updates (HTTP ${res.statusCode}).',
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Update manifest must be a JSON object.');
      }

      final manifest = UpdateManifest.fromJson(decoded);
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
          message: 'OJD SMS ERP is up to date (v$currentVersion).',
        );
      }

      return UpdateCheckResult(
        status: UpdateCheckStatus.updateAvailable,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        manifest: manifest,
        isMandatory: manifest.isMandatoryFor(currentVersion),
      );
    } on UpdateException catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        message: e.message,
      );
    } on FormatException catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        message: 'Invalid update manifest: ${e.message}',
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        message: 'Could not reach update server. Check your internet connection.',
      );
    }
  }

  Future<Directory> _resolveUpdateDir() async {
    final base = _downloadDirProvider != null
        ? await _downloadDirProvider()
        : await getTemporaryDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}OJD_SMS_ERP_Updates');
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

  /// Downloads, verifies size & SHA-256, and returns the verified installer [File].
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
    final finalFile = File('${dir.path}${Platform.pathSeparator}OJD_SMS_ERP_Setup_$safeVersion.exe');
    final partFile = File('${finalFile.path}.part');

    // Reuse an already-downloaded installer only if its size & SHA-256 match 100%.
    if (await finalFile.exists()) {
      final existingSize = await finalFile.length();
      final sizeOk = manifest.fileSize <= 0 || existingSize == manifest.fileSize;
      if (sizeOk) {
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

    if (manifest.fileSize > 0 && received != manifest.fileSize) {
      await _safeDelete(partFile);
      throw UpdateException(
        'Downloaded file size mismatch (expected ${manifest.fileSize} bytes, got $received bytes).',
      );
    }

    onVerifying?.call();
    final actualSha = await computeFileSha256(partFile);
    if (actualSha != manifest.sha256.toLowerCase()) {
      await _safeDelete(partFile);
      throw const UpdateException(
        'Security check failed: SHA-256 checksum does not match the release manifest. The download was deleted.',
      );
    }

    if (await finalFile.exists()) {
      await _safeDelete(finalFile);
    }
    return partFile.rename(finalFile.path);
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

typedef VoidCallback = void Function();

