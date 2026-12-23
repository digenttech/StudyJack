import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';

String fmtMoney(dynamic n) {
  final num val = n is num ? n : num.tryParse(n?.toString() ?? '0') ?? 0;
  final f = NumberFormat('#,##,##0', 'en_IN');
  return '₹${f.format(val)}';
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

void showToast(BuildContext context, String message, {bool isError = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontWeight: FontWeight.w500)),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      content: Text(message),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(
          style: danger ? ElevatedButton.styleFrom(backgroundColor: AppColors.danger) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? (isDark ? AppColors.darkBorder : AppColors.lightBorder)),
        boxShadow: isDark
            ? [const BoxShadow(color: Color(0x30000000), blurRadius: 14, offset: Offset(0, 4))]
            : [const BoxShadow(color: Color(0x080F172A), blurRadius: 10, offset: Offset(0, 2))],
      ),
      child: child,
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
        bg = isDark ? const Color(0x2610B981) : AppColors.successSoft;
        fg = isDark ? AppColors.successDark : AppColors.success;
        break;
      case BadgeVariant.warning:
        bg = isDark ? const Color(0x26F59E0B) : AppColors.warningSoft;
        fg = isDark ? AppColors.warningDark : AppColors.warning;
        break;
      case BadgeVariant.danger:
        bg = isDark ? const Color(0x26F43F5E) : AppColors.dangerSoft;
        fg = isDark ? AppColors.dangerDark : AppColors.danger;
        break;
      case BadgeVariant.neutral:
        bg = isDark ? AppColors.darkRaised : AppColors.lightRaised;
        fg = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
        break;
      case BadgeVariant.info:
        bg = isDark ? const Color(0x2638A3C7) : const Color(0x1A0F6B9B);
        fg = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700),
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
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AppCard(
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
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.12),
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
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? AppColors.darkMuted : AppColors.lightMuted,
              ),
            ),
          ],
        ),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkRaised : AppColors.lightRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: isDark ? AppColors.darkMuted : AppColors.lightMuted),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12.5, color: isDark ? AppColors.darkMuted : AppColors.lightMuted),
              textAlign: TextAlign.center,
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 12),
            action!,
          ],
        ],
      ),
    );
  }
}

class AppLoading extends StatelessWidget {
  final String label;
  const AppLoading({super.key, this.label = 'Loading...'});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 2.8),
            const SizedBox(height: 12),
            Text(label, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

