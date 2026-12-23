import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/update_info.dart';
import '../services/update_provider.dart';
import '../theme/app_theme.dart';

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

/// Non-dismissible full-screen gate shown for mandatory / security updates.
class MandatoryUpdateGate extends StatelessWidget {
  const MandatoryUpdateGate({super.key});

  @override
  Widget build(BuildContext context) {
    final updater = context.watch<UpdateProvider>();
    final manifest = updater.manifest;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (manifest == null) return const SizedBox.shrink();

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: _UpdateBody(
                  manifest: manifest,
                  updater: updater,
                  isMandatory: true,
                  isDark: isDark,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slim top notification banner displayed when an optional update is available.
class UpdateAvailableBanner extends StatelessWidget {
  const UpdateAvailableBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final updater = context.watch<UpdateProvider>();
    if (!updater.shouldShowOptionalBanner) return const SizedBox.shrink();
    final manifest = updater.manifest!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF102A43) : const Color(0xFFE6F4FA);
    final border = isDark ? const Color(0xFF2B587E) : const Color(0xFF9ACCE2);
    final accent = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(Icons.system_update_alt_rounded, color: accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              updater.state == UpdateState.downloading
                  ? 'Downloading v${manifest.version}... ${updater.downloadProgress != null ? '${(updater.downloadProgress! * 100).round()}%' : ''}'
                  : updater.state == UpdateState.verifying
                      ? 'Verifying v${manifest.version} checksum...'
                      : 'New version available: OJD SMS ERP v${manifest.version} (current: v${updater.currentVersion})',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.darkText : AppColors.lightText,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => updater.snoozeFor24Hours(),
            child: const Text('Later'),
          ),
          const SizedBox(width: 4),
          ElevatedButton(
            onPressed: () => showUpdateDialog(context),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            child: Text(
              updater.state == UpdateState.readyToInstall
                  ? 'Install & Restart'
                  : 'View & Update',
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the update modal dialog for the currently detected update.
Future<void> showUpdateDialog(BuildContext context) async {
  final updater = context.read<UpdateProvider>();
  final manifest = updater.manifest;
  if (manifest == null) return;
  updater.markDialogShown();

  await showDialog<void>(
    context: context,
    barrierDismissible: !updater.isMandatory,
    builder: (ctx) => Consumer<UpdateProvider>(
      builder: (context, u, _) {
        final m = u.manifest;
        if (m == null) return const SizedBox.shrink();
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return PopScope(
          canPop: !u.isMandatory,
          child: Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _UpdateBody(
                  manifest: m,
                  updater: u,
                  isMandatory: u.isMandatory,
                  isDark: isDark,
                  onClose: u.isMandatory ? null : () => Navigator.of(ctx).pop(),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Triggers a manual update check and displays clear feedback to the user.
Future<void> handleManualUpdateCheck(BuildContext context) async {
  final updater = context.read<UpdateProvider>();
  final messenger = ScaffoldMessenger.of(context);

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    const SnackBar(
      content: Text('Checking for updates...'),
      duration: Duration(seconds: 2),
    ),
  );

  final result = await updater.checkForUpdates(manual: true);
  if (!context.mounted) return;
  messenger.hideCurrentSnackBar();

  if (result.status == UpdateCheckStatus.updateAvailable && result.manifest != null) {
    if (!result.isMandatory) {
      await showUpdateDialog(context);
    }
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        result.status == UpdateCheckStatus.upToDate
            ? 'Up to Date'
            : result.status == UpdateCheckStatus.disabled
                ? 'Updates Not Configured'
                : 'Update Check Failed',
      ),
      content: Text(
        result.message ??
            'Current version: ${updater.versionLabel}',
      ),
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class _UpdateBody extends StatelessWidget {
  final UpdateManifest manifest;
  final UpdateProvider updater;
  final bool isMandatory;
  final bool isDark;
  final VoidCallback? onClose;

  const _UpdateBody({
    required this.manifest,
    required this.updater,
    required this.isMandatory,
    required this.isDark,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final muted = isDark ? AppColors.darkMuted : AppColors.lightMuted;
    final isSecurity = manifest.isSecurityUpdate;
    final badgeBg = isMandatory || isSecurity
        ? (isDark ? const Color(0xFF451A25) : AppColors.dangerSoft)
        : (isDark ? const Color(0xFF102A43) : const Color(0xFFE0F2FE));
    final badgeFg = isMandatory || isSecurity
        ? (isDark ? AppColors.dangerDark : AppColors.danger)
        : primary;
    final busy = updater.state == UpdateState.downloading ||
        updater.state == UpdateState.verifying ||
        updater.state == UpdateState.installing;
    final progress = updater.downloadProgress;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isSecurity
                    ? Icons.security_update_warning_rounded
                    : Icons.system_update_alt_rounded,
                color: badgeFg,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSecurity
                        ? 'Security Update Required'
                        : isMandatory
                            ? 'Required Update Available'
                            : 'Update Available',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'v${updater.currentVersion}  →  v${manifest.version}'
                    '${manifest.formattedFileSize.isNotEmpty ? '  •  ${manifest.formattedFileSize}' : ''}',
                    style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(8)),
          child: Text(
            isSecurity
                ? 'Mandatory security release — please update now to keep using OJD SMS ERP safely.'
                : isMandatory
                    ? 'This update is required to stay compatible with the live OJD SMS backend.'
                    : 'Verified with HTTPS + SHA-256 checksum. Your live data and login stay intact.',
            style: TextStyle(fontSize: 12, color: badgeFg, fontWeight: FontWeight.w600),
          ),
        ),
        if (manifest.releaseNotes.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text("What's New", style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 170),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final note in manifest.releaseNotes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('•  ', style: TextStyle(color: primary, fontWeight: FontWeight.w800)),
                          Expanded(child: Text(note, style: const TextStyle(fontSize: 13))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        if (busy) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  updater.statusMessage ?? '',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
              if (updater.state == UpdateState.downloading)
                Text(
                  updater.totalBytes > 0
                      ? '${_formatBytes(updater.receivedBytes)} / ${_formatBytes(updater.totalBytes)}'
                      : _formatBytes(updater.receivedBytes),
                  style: TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ],
        if (updater.state == UpdateState.error && updater.errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF451A25) : AppColors.dangerSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              updater.errorMessage!,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? AppColors.dangerDark : AppColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (updater.state == UpdateState.downloading)
              OutlinedButton(
                onPressed: updater.cancelDownload,
                child: const Text('Cancel'),
              ),
            if (!isMandatory && !busy) ...[
              TextButton(
                onPressed: () {
                  updater.skipCurrentVersion();
                  onClose?.call();
                },
                child: const Text('Skip Version'),
              ),
              OutlinedButton(
                onPressed: () {
                  updater.snoozeFor24Hours();
                  onClose?.call();
                },
                child: const Text('Remind Later'),
              ),
            ],
            if (!busy)
              ElevatedButton.icon(
                onPressed: () {
                  if (updater.state == UpdateState.readyToInstall) {
                    updater.installAndRestart();
                  } else {
                    updater.downloadAndInstall(autoInstall: true);
                  }
                },
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  updater.state == UpdateState.readyToInstall
                      ? 'Install & Restart'
                      : updater.state == UpdateState.error
                          ? 'Retry Update'
                          : 'Update & Restart',
                ),
              ),
          ],
        ),
      ],
    );
  }
}

