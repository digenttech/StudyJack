import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/update_info.dart';
import '../services/update_provider.dart';
import '../theme/app_theme.dart';
import 'app_animations.dart';

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Card(
                margin: const EdgeInsets.all(20),
                child: Padding(
                  padding: const EdgeInsets.all(24),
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
    final pct = updater.downloadProgress != null
        ? ' ${(updater.downloadProgress! * 100).round()}%'
        : '';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(Icons.system_update_alt_rounded, color: accent, size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              updater.state == UpdateState.downloading
                  ? 'Downloading v${manifest.version}...$pct'
                  : updater.state == UpdateState.verifying
                      ? 'Verifying v${manifest.version}...'
                      : updater.state == UpdateState.permissionRequired
                          ? 'Permission needed to install StudyJack v${manifest.version}'
                          : 'New update: StudyJack v${manifest.version} (yours: v${updater.currentVersion})',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.darkText : AppColors.lightText,
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (updater.state != UpdateState.downloading)
            TextButton(
              onPressed: () => updater.snoozeFor24Hours(),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Later'),
            ),
          const SizedBox(width: 4),
          ElevatedButton(
            onPressed: () => showUpdateDialog(context),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              updater.state == UpdateState.readyToInstall
                  ? 'Install'
                  : 'Update',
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

  await showAppDialog<void>(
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
            insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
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
    SnackBar(
      content: const Text(
        'Checking for StudyJack updates...',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      ),
      backgroundColor: AppColors.lightSidebarTop,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      duration: const Duration(seconds: 2),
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

  await showAppDialog<void>(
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
        result.message ?? 'Current version: ${updater.versionLabel}',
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
    final needsPermission = updater.state == UpdateState.permissionRequired;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: badgeFg.withValues(alpha: 0.28), width: 1.2),
              ),
              clipBehavior: Clip.antiAlias,
              child: isSecurity
                  ? ColoredBox(
                      color: badgeBg,
                      child: Icon(
                        Icons.security_update_warning_rounded,
                        color: badgeFg,
                        size: 25,
                      ),
                    )
                  : Image.asset(
                      'assets/images/studyjack_logo.png',
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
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
                            : 'StudyJack Update Available',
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
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(9)),
          child: Text(
            isSecurity
                ? 'Mandatory security release — please update now to keep using StudyJack safely.'
                : isMandatory
                    ? 'This update is required to continue using StudyJack with the latest features.'
                    : _isAndroid
                        ? 'One-tap update directly on your phone. Your login and data stay completely safe.'
                        : 'Verified HTTPS update. Your live data and login stay intact.',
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
                      padding: const EdgeInsets.only(bottom: 5),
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
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(value: progress, minHeight: 7),
          ),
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
        if (needsPermission) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF3A2D12) : AppColors.warningSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              'Tap "Allow Permission" below, turn ON "Allow from this source" for StudyJack, and come right back — installation will start automatically.',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? AppColors.warningDark : AppColors.warning,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (updater.state == UpdateState.readyToInstall && _isAndroid && !busy) ...[
          const SizedBox(height: 12),
          Text(
            updater.statusMessage ?? 'Update downloaded and ready to install.',
            style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600),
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
                child: const Text('Skip'),
              ),
              OutlinedButton(
                onPressed: () {
                  updater.snoozeFor24Hours();
                  onClose?.call();
                },
                child: const Text('Later'),
              ),
            ],
            if (!busy && (updater.state == UpdateState.error || _isAndroid))
              TextButton.icon(
                onPressed: updater.openDownloadInBrowser,
                icon: const Icon(Icons.open_in_browser_rounded, size: 17),
                label: const Text('Browser'),
              ),
            if (needsPermission && !busy)
              ElevatedButton.icon(
                onPressed: updater.openInstallPermissionSettings,
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: const Text('Allow Permission'),
              ),
            if (!busy && !needsPermission)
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
                      ? (_isAndroid ? 'Install Now' : 'Install & Restart')
                      : updater.state == UpdateState.error
                          ? 'Retry Update'
                          : (_isAndroid ? 'Update Now' : 'Update & Restart'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
