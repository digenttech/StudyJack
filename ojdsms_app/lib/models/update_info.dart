/// Metadata describing a published Windows desktop release (`latest.json`).
class UpdateManifest {
  final String version;
  final int buildNumber;
  final bool mandatory;
  final bool isSecurityUpdate;
  final String? minSupportedVersion;
  final String? releaseDate;
  final String title;
  final List<String> releaseNotes;
  final String downloadUrl;
  final String sha256;
  final int fileSize;
  final String platform;

  const UpdateManifest({
    required this.version,
    required this.buildNumber,
    required this.mandatory,
    required this.isSecurityUpdate,
    this.minSupportedVersion,
    this.releaseDate,
    required this.title,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.sha256,
    required this.fileSize,
    required this.platform,
  });

  static final RegExp _semverRe = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:[+-].*)?$');
  static final RegExp _sha256Re = RegExp(r'^[a-fA-F0-9]{64}$');

  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    final version = (json['version'] ?? '').toString().trim();
    if (!_semverRe.hasMatch(version)) {
      throw FormatException('Invalid release version: "$version"');
    }

    final downloadUrl = (json['downloadUrl'] ?? '').toString().trim();
    final parsedUri = Uri.tryParse(downloadUrl);
    if (parsedUri == null || !parsedUri.hasScheme || parsedUri.host.isEmpty) {
      throw FormatException('Invalid download URL: "$downloadUrl"');
    }
    final lowerPath = parsedUri.path.toLowerCase();
    if (!lowerPath.endsWith('.exe')) {
      throw FormatException('Update package must be a Windows .exe installer.');
    }
    String decodedRawUrl;
    try {
      decodedRawUrl = Uri.decodeFull(downloadUrl);
    } catch (_) {
      throw FormatException('Invalid URL encoding in downloadUrl.');
    }
    if (downloadUrl.contains('..') ||
        decodedRawUrl.contains('..') ||
        parsedUri.path.contains('..')) {
      throw FormatException('Invalid download path.');
    }

    final sha256 = (json['sha256'] ?? '').toString().trim().toLowerCase();
    if (!_sha256Re.hasMatch(sha256)) {
      throw FormatException('Missing or invalid SHA-256 checksum in update manifest.');
    }

    final platform = (json['platform'] ?? 'windows-x64').toString().trim().toLowerCase();
    if (platform.isNotEmpty && platform != 'windows-x64' && platform != 'windows') {
      throw FormatException('Update package platform "$platform" does not match windows-x64.');
    }

    final rawNotes = json['releaseNotes'];
    final notes = <String>[];
    if (rawNotes is List) {
      for (final item in rawNotes) {
        final s = item.toString().trim();
        if (s.isNotEmpty) notes.add(s);
      }
    } else if (rawNotes is String && rawNotes.trim().isNotEmpty) {
      for (final line in rawNotes.split('\n')) {
        final s = line.replaceFirst(RegExp(r'^[-*•]\s*'), '').trim();
        if (s.isNotEmpty) notes.add(s);
      }
    }

    final rawMin = json['minSupportedVersion']?.toString().trim();
    final minSupported = (rawMin != null && rawMin.isNotEmpty && _semverRe.hasMatch(rawMin))
        ? rawMin
        : null;

    final buildRaw = json['buildNumber'];
    final buildNumber = buildRaw is int
        ? buildRaw
        : int.tryParse(buildRaw?.toString() ?? '') ?? 0;

    final sizeRaw = json['fileSize'];
    final fileSize = sizeRaw is int
        ? sizeRaw
        : int.tryParse(sizeRaw?.toString() ?? '') ?? 0;

    final titleRaw = (json['title'] ?? '').toString().trim();
    return UpdateManifest(
      version: version,
      buildNumber: buildNumber < 0 ? 0 : buildNumber,
      mandatory: json['mandatory'] == true,
      isSecurityUpdate: json['isSecurityUpdate'] == true,
      minSupportedVersion: minSupported,
      releaseDate: json['releaseDate']?.toString().trim(),
      title: titleRaw.isNotEmpty ? titleRaw : 'OJD SMS ERP v$version',
      releaseNotes: notes,
      downloadUrl: downloadUrl,
      sha256: sha256,
      fileSize: fileSize < 0 ? 0 : fileSize,
      platform: platform.isEmpty ? 'windows-x64' : platform,
    );
  }

  /// Parses `major.minor.patch` from a version string (ignoring `+build` / `-prerelease`).
  static List<int> parseSemver(String version) {
    final clean = version.trim().replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final m = _semverRe.firstMatch(clean);
    if (m == null) return const [0, 0, 0];
    return [
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    ];
  }

  /// Returns < 0 if [a] < [b], 0 if equal, > 0 if [a] > [b].
  static int compareVersions(String a, String b) {
    final pa = parseSemver(a);
    final pb = parseSemver(b);
    for (var i = 0; i < 3; i++) {
      if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
    }
    return 0;
  }

  /// True when this release is newer than [currentVersion]+[currentBuild].
  bool isNewerThan(String currentVersion, int currentBuild) {
    final cmp = compareVersions(version, currentVersion);
    if (cmp != 0) return cmp > 0;
    return buildNumber > currentBuild;
  }

  /// True when users must install this release before continuing to use the app.
  bool isMandatoryFor(String currentVersion) {
    if (mandatory || isSecurityUpdate) return true;
    if (minSupportedVersion != null &&
        compareVersions(currentVersion, minSupportedVersion!) < 0) {
      return true;
    }
    return false;
  }

  String get formattedFileSize {
    if (fileSize <= 0) return '';
    final mb = fileSize / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    final kb = fileSize / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }
}

enum UpdateCheckStatus {
  disabled,
  upToDate,
  updateAvailable,
  error,
}

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final String currentVersion;
  final int currentBuild;
  final UpdateManifest? manifest;
  final bool isMandatory;
  final String? message;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    required this.currentBuild,
    this.manifest,
    this.isMandatory = false,
    this.message,
  });
}

