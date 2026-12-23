import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojdsms_app/models/update_info.dart';
import 'package:ojdsms_app/services/update_service.dart';

void main() {
  group('UpdateManifest validation & version rules', () {
    final validSha = 'a' * 64;

    test('compares semantic versions and build numbers accurately', () {
      expect(UpdateManifest.compareVersions('1.0.0', '1.0.0'), 0);
      expect(UpdateManifest.compareVersions('1.0.1', '1.0.0'), greaterThan(0));
      expect(UpdateManifest.compareVersions('1.10.0', '1.2.9'), greaterThan(0));
      expect(UpdateManifest.compareVersions('0.9.9', '1.0.0'), lessThan(0));
      expect(UpdateManifest.compareVersions('v2.0.0', '1.9.9'), greaterThan(0));

      final sameVersionHigherBuild = UpdateManifest.fromJson({
        'version': '1.0.0',
        'buildNumber': 2,
        'downloadUrl': 'https://github.com/org/repo/releases/download/v1.0.0/OJD_SMS_ERP_Setup_1.0.0.exe',
        'sha256': validSha,
        'fileSize': 1024,
      });
      expect(sameVersionHigherBuild.isNewerThan('1.0.0', 1), isTrue);
      expect(sameVersionHigherBuild.isNewerThan('1.0.0', 2), isFalse);
      expect(sameVersionHigherBuild.isNewerThan('1.0.0', 3), isFalse);
    });

    test('flags mandatory updates via mandatory, isSecurityUpdate, or minSupportedVersion', () {
      final optional = UpdateManifest.fromJson({
        'version': '1.1.0',
        'buildNumber': 2,
        'mandatory': false,
        'isSecurityUpdate': false,
        'minSupportedVersion': '1.0.0',
        'downloadUrl': 'https://github.com/org/repo/releases/download/v1.1.0/OJD_SMS_ERP_Setup_1.1.0.exe',
        'sha256': validSha,
      });
      expect(optional.isMandatoryFor('1.0.0'), isFalse);
      expect(optional.isMandatoryFor('0.9.5'), isTrue);

      final security = UpdateManifest.fromJson({
        'version': '1.0.1',
        'buildNumber': 2,
        'isSecurityUpdate': true,
        'downloadUrl': 'https://github.com/org/repo/releases/download/v1.0.1/OJD_SMS_ERP_Setup_1.0.1.exe',
        'sha256': validSha,
      });
      expect(security.isMandatoryFor('1.0.0'), isTrue);
    });

    test('rejects invalid SHA-256, non-.exe installer, and path traversal', () {
      expect(
        () => UpdateManifest.fromJson({
          'version': '1.1.0',
          'downloadUrl': 'https://github.com/org/repo/releases/download/v1.1.0/setup.exe',
          'sha256': 'not-a-sha256',
        }),
        throwsFormatException,
      );
      expect(
        () => UpdateManifest.fromJson({
          'version': '1.1.0',
          'downloadUrl': 'https://github.com/org/repo/releases/download/v1.1.0/setup.bat',
          'sha256': validSha,
        }),
        throwsFormatException,
      );
      expect(
        () => UpdateManifest.fromJson({
          'version': '1.1.0',
          'downloadUrl': 'https://github.com/org/repo/releases/download/../evil.exe',
          'sha256': validSha,
        }),
        throwsFormatException,
      );
      expect(
        () => UpdateManifest.fromJson({
          'version': '1.1.0',
          'downloadUrl': 'https://github.com/org/repo/releases/download/%2e%2e/evil.exe',
          'sha256': validSha,
        }),
        throwsFormatException,
      );
    });
  });

  group('UpdateService security checks', () {
    test('enforces HTTPS and trusted host allowlist by default', () {
      final service = UpdateService(
        manifestUrl: 'https://github.com/org/repo/releases/latest/download/latest.json',
        allowLocalUpdateTest: false,
      );
      expect(
        service.isTrustedUrl(Uri.parse('https://github.com/org/repo/releases/download/v1.0.0/app.exe')),
        isTrue,
      );
      expect(
        service.isTrustedUrl(Uri.parse('https://objects.githubusercontent.com/some-asset.exe')),
        isTrue,
      );
      expect(
        service.isTrustedUrl(Uri.parse('http://github.com/org/repo/releases/download/v1.0.0/app.exe')),
        isFalse,
      );
      expect(
        service.isTrustedUrl(Uri.parse('https://evil.example.com/app.exe')),
        isFalse,
      );
      expect(
        service.isTrustedUrl(Uri.parse('http://127.0.0.1:8080/latest.json')),
        isFalse,
      );
      service.dispose();
    });
  });

  group('End-to-end local HTTP update server workflow', () {
    late HttpServer server;
    late Directory tempDir;
    late Uint8List validPayload;
    late String validSha;
    late String mode;
    late List<String> launchedArgs;
    File? launchedFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ojdsms_update_test_');
      // Fake installer payload (~128 KB) to test streaming download + progress + SHA-256.
      validPayload = Uint8List.fromList(List<int>.generate(131072, (i) => i % 251));
      validSha = sha256.convert(validPayload).toString();
      mode = 'optional';
      launchedArgs = [];
      launchedFile = null;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final baseUrl = 'http://127.0.0.1:${server.port}';
        if (req.uri.path == '/latest.json') {
          req.response.headers.contentType = ContentType.json;
          if (mode == 'optional') {
            req.response.write(jsonEncode({
              'version': '1.2.0',
              'buildNumber': 5,
              'mandatory': false,
              'isSecurityUpdate': false,
              'title': 'OJD SMS ERP v1.2.0',
              'releaseNotes': ['Faster dashboard', 'Updated fee receipt export'],
              'downloadUrl': '$baseUrl/redirect-installer.exe',
              'sha256': validSha,
              'fileSize': validPayload.length,
              'platform': 'windows-x64',
            }));
          } else if (mode == 'security') {
            req.response.write(jsonEncode({
              'version': '1.2.1',
              'buildNumber': 6,
              'mandatory': true,
              'isSecurityUpdate': true,
              'minSupportedVersion': '1.2.0',
              'releaseNotes': ['Critical TLS/auth patch'],
              'downloadUrl': '$baseUrl/OJD_SMS_ERP_Setup_1.2.1.exe',
              'sha256': validSha,
              'fileSize': validPayload.length,
              'platform': 'windows-x64',
            }));
          } else if (mode == 'tampered') {
            req.response.write(jsonEncode({
              'version': '1.3.0',
              'buildNumber': 7,
              'downloadUrl': '$baseUrl/tampered.exe',
              'sha256': validSha,
              'fileSize': validPayload.length,
              'platform': 'windows-x64',
            }));
          } else if (mode == 'evil-redirect') {
            req.response.write(jsonEncode({
              'version': '1.4.0',
              'buildNumber': 8,
              'downloadUrl': '$baseUrl/evil-redirect.exe',
              'sha256': validSha,
              'fileSize': validPayload.length,
              'platform': 'windows-x64',
            }));
          } else {
            req.response.write(jsonEncode({
              'version': '1.0.0',
              'buildNumber': 1,
              'downloadUrl': '$baseUrl/OJD_SMS_ERP_Setup_1.0.0.exe',
              'sha256': validSha,
              'fileSize': validPayload.length,
              'platform': 'windows-x64',
            }));
          }
          await req.response.close();
          return;
        }

        if (req.uri.path == '/redirect-installer.exe') {
          req.response.statusCode = HttpStatus.found;
          req.response.headers.set('location', '/OJD_SMS_ERP_Setup_1.2.0.exe');
          await req.response.close();
          return;
        }

        if (req.uri.path == '/evil-redirect.exe') {
          req.response.statusCode = HttpStatus.found;
          req.response.headers.set('location', 'https://untrusted.example.com/evil.exe');
          await req.response.close();
          return;
        }

        if (req.uri.path == '/tampered.exe') {
          final bad = Uint8List.fromList(validPayload);
          bad[0] ^= 0xFF;
          req.response.headers.contentType = ContentType.binary;
          req.response.contentLength = bad.length;
          req.response.add(bad);
          await req.response.close();
          return;
        }

        if (req.uri.path.endsWith('.exe')) {
          req.response.headers.contentType = ContentType.binary;
          req.response.contentLength = validPayload.length;
          req.response.add(validPayload);
          await req.response.close();
          return;
        }

        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    UpdateService makeService() => UpdateService(
          manifestUrl: 'http://127.0.0.1:${server.port}/latest.json',
          allowLocalUpdateTest: true,
          downloadDirProvider: () async => tempDir,
          installerLauncher: (file, args) async {
            launchedFile = file;
            launchedArgs = args;
          },
        );

    test('optional update: detects, follows trusted redirect, downloads, verifies SHA-256, and launches installer', () async {
      mode = 'optional';
      final service = makeService();
      final check = await service.checkForUpdates(currentVersion: '1.0.0', currentBuild: 1);

      expect(check.status, UpdateCheckStatus.updateAvailable);
      expect(check.isMandatory, isFalse);
      expect(check.manifest?.version, '1.2.0');
      expect(check.manifest?.releaseNotes, hasLength(2));

      final progressEvents = <int>[];
      var verified = false;
      final installer = await service.downloadAndVerify(
        check.manifest!,
        onProgress: (received, total) => progressEvents.add(received),
        onVerifying: () => verified = true,
      );

      expect(progressEvents, isNotEmpty);
      expect(progressEvents.last, validPayload.length);
      expect(verified, isTrue);
      expect(await installer.exists(), isTrue);
      expect(await UpdateService.computeFileSha256(installer), validSha);

      var exited = false;
      await service.launchInstallerAndRestart(
        installer,
        exitApp: false,
        onBeforeExit: () async => exited = true,
      );
      expect(launchedFile?.path, installer.path);
      expect(launchedArgs, contains('/VERYSILENT'));
      expect(launchedArgs, contains('/RELAUNCH=1'));
      expect(exited, isTrue);
      service.dispose();
    });

    test('mandatory security update: marks isMandatory true', () async {
      mode = 'security';
      final service = makeService();
      final check = await service.checkForUpdates(currentVersion: '1.0.0', currentBuild: 1);

      expect(check.status, UpdateCheckStatus.updateAvailable);
      expect(check.isMandatory, isTrue);
      expect(check.manifest?.isSecurityUpdate, isTrue);
      service.dispose();
    });

    test('tampered payload: fails SHA-256 verification and deletes file', () async {
      mode = 'tampered';
      final service = makeService();
      final check = await service.checkForUpdates(currentVersion: '1.0.0', currentBuild: 1);
      expect(check.status, UpdateCheckStatus.updateAvailable);

      await expectLater(
        () => service.downloadAndVerify(check.manifest!),
        throwsA(isA<UpdateException>()),
      );

      final updateDir = Directory('${tempDir.path}${Platform.pathSeparator}OJD_SMS_ERP_Updates');
      expect(await updateDir.list().toList(), isEmpty);
      service.dispose();
    });

    test('redirect to untrusted host is blocked', () async {
      mode = 'evil-redirect';
      final service = makeService();
      final check = await service.checkForUpdates(currentVersion: '1.0.0', currentBuild: 1);
      expect(check.status, UpdateCheckStatus.updateAvailable);

      await expectLater(
        () => service.downloadAndVerify(check.manifest!),
        throwsA(
          predicate((e) => e is UpdateException && e.message.contains('untrusted')),
        ),
      );
      service.dispose();
    });

    test('up to date when remote version matches local', () async {
      mode = 'uptodate';
      final service = makeService();
      final check = await service.checkForUpdates(currentVersion: '1.0.0', currentBuild: 1);
      expect(check.status, UpdateCheckStatus.upToDate);
      service.dispose();
    });
  });
}

