/// Central environment config.
/// Defaults to the live Render backend across all platforms
/// (Android, iOS, macOS, Windows, Web).
/// Override for local dev using:
///   flutter run --dart-define=API_BASE_URL=http://localhost:5000/api/v1
///
/// Auto-update configuration (Windows desktop):
///   --dart-define=UPDATE_MANIFEST_URL=https://github.com/<OWNER>/<REPO>/releases/latest/download/latest.json
///   --dart-define=UPDATE_ALLOWED_HOSTS=github.com,objects.githubusercontent.com
///   --dart-define=APP_VERSION=1.0.0
///   --dart-define=APP_BUILD=1
class AppEnv {
  static const String defaultProductionBaseUrl =
      'https://student-management-system-mern-mnmr.onrender.com/api/v1';

  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// URL to the hosted `latest.json` update manifest (e.g. GitHub Releases).
  /// Leave empty until a release repository URL is configured at build time.
  static const String updateManifestUrl =
      String.fromEnvironment('UPDATE_MANIFEST_URL');

  static const String _definedAllowedHosts =
      String.fromEnvironment('UPDATE_ALLOWED_HOSTS');

  static const String _defaultAllowedHosts =
      'github.com,'
      'api.github.com,'
      'objects.githubusercontent.com,'
      'release-assets.githubusercontent.com,'
      'student-management-system-mern-mnmr.onrender.com';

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

  static List<String> get updateAllowedHosts {
    final raw =
        _definedAllowedHosts.isNotEmpty ? _definedAllowedHosts : _defaultAllowedHosts;
    return raw
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static String getCurrentFinancialYear() {
    final now = DateTime.now();
    final y = now.month >= 4 ? now.year : now.year - 1;
    return '$y-${y + 1}';
  }
}
