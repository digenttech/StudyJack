import 'package:flutter/foundation.dart';

/// Central environment config for StudyJack.
/// Defaults to the live backend across all platforms (Android & Windows).
/// Override for local dev using:
///   flutter run --dart-define=API_BASE_URL=http://localhost:5000/api/v1
///
/// Auto-update configuration (connected directly to server `.env` by default):
///   GET <API_BASE_URL>/public/app-update?platform=<android|windows>
/// Optional overrides:
///   --dart-define=UPDATE_MANIFEST_URL=https://github.com/<OWNER>/<REPO>/releases/latest/download/latest.json
///   --dart-define=UPDATE_ALLOWED_HOSTS=github.com,objects.githubusercontent.com
///   --dart-define=UPDATE_CHECK_INTERVAL_SECONDS=300
///   --dart-define=APP_VERSION=1.0.2
///   --dart-define=APP_BUILD=3
class AppEnv {
  static const String appName = 'StudyJack';

  static const String defaultProductionBaseUrl =
      'https://studyjack.onrender.com/api/v1';

  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  static const String defaultUpdateManifestUrl =
      'https://github.com/digenttech/StudyJack/releases/latest/download/latest.json';

  static const String _definedManifestUrl =
      String.fromEnvironment('UPDATE_MANIFEST_URL');

  /// Hosted `latest.json` manifest URL (fallback if server update URL is unavailable).
  static String get updateManifestUrl =>
      _definedManifestUrl.isNotEmpty ? _definedManifestUrl : defaultUpdateManifestUrl;

  static const String _definedAllowedHosts =
      String.fromEnvironment('UPDATE_ALLOWED_HOSTS');

  static const String _defaultAllowedHosts =
      'github.com,'
      'api.github.com,'
      'objects.githubusercontent.com,'
      'release-assets.githubusercontent.com,'
      'githubusercontent.com,'
      'studyjack.onrender.com';

  static const int defaultUpdateCheckIntervalSeconds = 300;
  static const String _definedCheckInterval =
      String.fromEnvironment('UPDATE_CHECK_INTERVAL_SECONDS');

  /// Only set true in automated local test builds/runs. Never enabled in release builds.
  static const bool allowLocalUpdateTest =
      bool.fromEnvironment('ALLOW_LOCAL_UPDATE_TEST');

  static const String appVersionOverride = String.fromEnvironment('APP_VERSION');
  static const String appBuildOverride = String.fromEnvironment('APP_BUILD');

  static String get apiBaseUrl {
    if (_definedBaseUrl.isNotEmpty) {
      return _definedBaseUrl.replaceAll(RegExp(r'/+$'), '');
    }
    return defaultProductionBaseUrl;
  }

  /// Current platform query value sent to `/public/app-update`.
  static String get updatePlatform {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.windows:
        return 'windows';
      default:
        return 'other';
    }
  }

  /// Live server `.env`-backed update endpoint.
  static String get serverUpdateUrl =>
      '$apiBaseUrl/public/app-update?platform=$updatePlatform';

  static int get updateCheckIntervalSeconds {
    final parsed = int.tryParse(_definedCheckInterval);
    if (parsed == null || parsed <= 0) return defaultUpdateCheckIntervalSeconds;
    return parsed.clamp(30, 86400);
  }

  static List<String> get updateAllowedHosts {
    final raw =
        _definedAllowedHosts.isNotEmpty ? _definedAllowedHosts : _defaultAllowedHosts;
    final hosts = raw
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet();

    // Always trust the configured API host itself (supports custom self-hosted backends).
    final apiHost = Uri.tryParse(apiBaseUrl)?.host.toLowerCase();
    if (apiHost != null && apiHost.isNotEmpty) {
      hosts.add(apiHost);
    }
    return hosts.toList();
  }

  static String getCurrentFinancialYear() {
    final now = DateTime.now();
    final y = now.month >= 4 ? now.year : now.year - 1;
    return '$y-${y + 1}';
  }
}
