import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import 'app_animations.dart';

String fmtMoney(dynamic n) {
  final num val = n is num ? n : num.tryParse(n?.toString() ?? '0') ?? 0;
  final f = NumberFormat('#,##,##0', 'en_IN');
  return '₹${f.format(val)}';
}

/// Safely extracts a list of JSON maps from plain arrays or paginated `{ items, data }` envelopes.
List<Map<String, dynamic>> parseApiList(dynamic raw, [String? altKey]) {
  final value = raw is Map
      ? ((altKey != null ? raw[altKey] : null) ?? raw['items'] ?? raw['data'])
      : raw;
  if (value is! List) return [];
  return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

/// ALWAYS formats date as dd/mm/yy regardless of OS/system locale.
String fmtDate(dynamic d) {
  if (d == null) return '—';
  final s = d.toString().trim();
  if (s.isEmpty) return '—';
  final isoMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (isoMatch != null && !s.contains('T')) {
    return '${isoMatch.group(3)}/${isoMatch.group(2)}/${isoMatch.group(1)!.substring(2)}';
  }
  final dt = d is DateTime ? d : DateTime.tryParse(s)?.toLocal();
  if (dt == null) return '—';
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  final yy = (dt.year % 100).toString().padLeft(2, '0');
  return '$dd/$mm/$yy';
}

String toInputDate([DateTime? d]) {
  final dt = d ?? DateTime.now();
  return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}

/// High-contrast floating snackbar toast that stays crisp & readable in both light and dark modes.
void showToast(BuildContext context, String message, {bool isError = false}) {
  final bg = isError ? AppColors.danger : AppColors.successSolid;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        duration: Duration(milliseconds: isError ? 3600 : 2600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
        ),
        elevation: 8,
      ),
    );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool danger = false,
}) async {
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
      content: Text(message),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(
          style: danger
              ? ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Polished responsive modal dialog shell with a pinned header, hairline dividers around
/// the scrollable body (preventing jarring half-clipped fields), and a clean action footer.
class AppFormDialog extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;
  final Widget? topBanner;
  final bool scrollable;

  const AppFormDialog({
    super.key,
    required this.title,
    required this.child,
    required this.actions,
    this.subtitle,
    this.icon,
    this.maxWidth = 520,
    this.topBanner,
    this.scrollable = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final isCompact = media.size.width < 520;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final card = isDark ? AppColors.darkCard : AppColors.lightCard;
    final maxDialogHeight = (media.size.height - media.viewInsets.bottom - 52).clamp(260.0, 760.0);

    return Dialog(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 28,
        vertical: isCompact ? 18 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: maxDialogHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: EdgeInsets.fromLTRB(isCompact ? 16 : 22, isCompact ? 15 : 18, 10, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.16 : 0.1),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: primary.withValues(alpha: 0.25)),
                      ),
                      child: Icon(icon, size: 19, color: primary),
                    ),
                    const SizedBox(width: 11),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontSize: isCompact ? 17 : 18.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            height: 1.2,
                            color: isDark ? AppColors.darkText : AppColors.lightText,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? AppColors.darkMuted : AppColors.lightMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: isDark ? AppColors.darkMuted : AppColors.lightMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (topBanner != null) ...[
              Padding(
                padding: EdgeInsets.fromLTRB(isCompact ? 16 : 22, 0, isCompact ? 16 : 22, 12),
                child: topBanner!,
              ),
            ],
            Divider(height: 1, color: border),
            // Body
            Flexible(
              fit: FlexFit.loose,
              child: scrollable
                  ? SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 16 : 22,
                        16,
                        isCompact ? 16 : 22,
                        20,
                      ),
                      child: child,
                    )
                  : Padding(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 16 : 22,
                        14,
                        isCompact ? 16 : 22,
                        14,
                      ),
                      child: child,
                    ),
            ),
            Divider(height: 1, color: border),
            // Footer
            Container(
              color: isDark ? const Color(0xFF0E1723) : const Color(0xFFF3F0EA),
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 14 : 20,
                vertical: isCompact ? 11 : 13,
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Responsive search + action toolbar that wraps cleanly on narrow mobile screens
/// so buttons and inputs NEVER overflow past the viewport edge.
class ResponsiveSearchActionBar extends StatelessWidget {
  final Widget? leading;
  final String searchHint;
  final ValueChanged<String>? onSearchChanged;
  final List<Widget> actions;

  const ResponsiveSearchActionBar({
    super.key,
    this.leading,
    this.searchHint = 'Search...',
    this.onSearchChanged,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 640;
        final hasSearch = onSearchChanged != null;

        final searchBox = hasSearch
            ? TextField(
                decoration: InputDecoration(
                  hintText: searchHint,
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  isDense: true,
                ),
                onChanged: onSearchChanged,
              )
            : null;

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  if (searchBox != null) Expanded(child: searchBox),
                  if (searchBox != null && actions.isNotEmpty) const SizedBox(width: 8),
                  for (int i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    actions[i],
                  ],
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            if (leading != null) Expanded(child: leading!),
            if (leading == null) const Spacer(),
            if (searchBox != null) ...[
              const SizedBox(width: 12),
              SizedBox(width: 230, child: searchBox),
            ],
            for (final action in actions) ...[
              const SizedBox(width: 8),
              action,
            ],
          ],
        );
      },
    );
  }
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final VoidCallback? onTap;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);
    final container = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? (isDark ? AppColors.darkBorder : AppColors.lightBorder)),
        boxShadow: isDark
            ? [const BoxShadow(color: Color(0x36000000), blurRadius: 16, offset: Offset(0, 5))]
            : [const BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 3))],
      ),
      child: child,
    );
    if (onTap == null) return container;
    return AnimatedPressable(
      onTap: onTap,
      borderRadius: radius,
      child: container,
    );
  }
}

enum BadgeVariant { info, success, warning, danger, neutral }

class StatusBadge extends StatelessWidget {
  final String label;
  final BadgeVariant variant;

  const StatusBadge({super.key, required this.label, this.variant = BadgeVariant.info});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color bg;
    Color fg;
    switch (variant) {
      case BadgeVariant.success:
        bg = isDark ? const Color(0x2B10B981) : AppColors.successSoft;
        fg = isDark ? AppColors.successDark : AppColors.success;
        break;
      case BadgeVariant.warning:
        bg = isDark ? const Color(0x2BF59E0B) : AppColors.warningSoft;
        fg = isDark ? AppColors.warningDark : AppColors.warning;
        break;
      case BadgeVariant.danger:
        bg = isDark ? const Color(0x2BF43F5E) : AppColors.dangerSoft;
        fg = isDark ? AppColors.dangerDark : AppColors.danger;
        break;
      case BadgeVariant.neutral:
        bg = isDark ? AppColors.darkRaised : AppColors.lightRaised;
        fg = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
        break;
      case BadgeVariant.info:
        bg = isDark ? const Color(0x2B38A3C7) : const Color(0x1A0F6B9B);
        fg = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

class KpiCard extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const KpiCard({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isDark ? AppColors.darkText : AppColors.lightText,
                  ),
                ),
              ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.16 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 17, color: primary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkMuted : AppColors.lightMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    return FadeSlideEntrance(
      offsetY: 10,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkRaised : AppColors.lightRaised,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.14 : 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 26, color: primary),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2),
              textAlign: TextAlign.center,
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12.5, height: 1.4, color: isDark ? AppColors.darkMuted : AppColors.lightMuted),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 14),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class AppLoading extends StatelessWidget {
  final String label;
  const AppLoading({super.key, this.label = 'Loading...'});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: FadeSlideEntrance(
          offsetY: 8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StudyJackLoader(color: primary, size: 78),
              const SizedBox(height: 16),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppTheme.displayFont,
                  color: isDark ? AppColors.darkText : AppColors.lightText,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 9),
              LoaderDots(color: primary),
            ],
          ),
        ),
      ),
    );
  }
}
