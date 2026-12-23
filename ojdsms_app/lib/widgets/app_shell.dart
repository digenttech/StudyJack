import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/section_hold.dart';
import '../services/auth_provider.dart';
import '../services/theme_provider.dart';
import '../services/update_provider.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';
import 'update_dialog.dart';

class NavItem {
  final String id;
  final String label;
  final IconData icon;
  final String? permKey;
  final bool isHeld;
  final String? section;

  const NavItem({
    required this.id,
    required this.label,
    required this.icon,
    this.permKey,
    this.isHeld = false,
    this.section,
  });
}

/// Adaptive cross-platform workspace shell:
/// - Desktop/macOS/Windows/Tablet (>= 960px): docked ocean sidebar + transparent pill topbar
/// - Mobile (Android/iOS < 960px): slide-out ocean drawer + compact pill topbar
class AppShell extends StatelessWidget {
  final String title;
  final String activeId;
  final List<NavItem> items;
  final ValueChanged<String> onSelect;
  final Widget child;
  final bool isStudentPortal;

  const AppShell({
    super.key,
    required this.title,
    required this.activeId,
    required this.items,
    required this.onSelect,
    required this.child,
    this.isStudentPortal = false,
  });

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length.clamp(1, 2)).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _buildSidebar(BuildContext context, {bool inDrawer = false}) {
    final auth = context.watch<AuthProvider>();
    final updater = context.watch<UpdateProvider>();
    final user = auth.user;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final top = isDark ? AppColors.darkSidebarTop : AppColors.lightSidebarTop;
    final mid = isDark ? AppColors.darkSidebarMid : AppColors.lightSidebarMid;
    final bot = isDark ? AppColors.darkSidebarBot : AppColors.lightSidebarBot;
    final activeText = isDark ? const Color(0xFF0B253E) : AppColors.lightSidebarTop;
    final activePill = isDark ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC);

    return Container(
      width: 260,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, mid, bot],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'OJD',
                      style: TextStyle(color: top, fontWeight: FontWeight.w900, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'OJD SMS',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: const Text(
                                'ERP',
                                style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          isStudentPortal ? 'Student Portal' : 'IT Consulting Pvt. Ltd.',
                          style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  if (inDrawer)
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white, size: 20),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.white.withOpacity(0.12)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                    child: Text(
                      isStudentPortal ? 'STUDENT PORTAL' : 'WORKSPACE',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  for (final item in items) ...[
                    _SidebarTile(
                      item: item,
                      active: activeId == item.id,
                      activePill: activePill,
                      activeText: activeText,
                      onTap: () {
                        if (inDrawer) Navigator.pop(context);
                        onSelect(item.id);
                      },
                    ),
                    const SizedBox(height: 4),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.16),
                border: Border(top: BorderSide(color: Colors.white.withOpacity(0.12))),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _initials(user?.name ?? 'User'),
                          style: TextStyle(color: top, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user?.name ?? 'User',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                            Text(
                              isStudentPortal
                                  ? (user?.studentCode ?? user?.enquiryNo ?? 'Student')
                                  : (user?.roleType ?? 'Staff'),
                              style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Logout',
                        onPressed: () async {
                          final ok = await confirmDialog(
                            context,
                            title: 'Logout',
                            message: 'Are you sure you want to sign out?',
                            confirmLabel: 'Logout',
                            danger: true,
                          );
                          if (ok) await auth.logout();
                        },
                        icon: const Icon(Icons.logout_rounded, color: Colors.white, size: 19),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'OJD SMS ERP ${updater.versionLabel}',
                          style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 10.5),
                        ),
                        InkWell(
                          onTap: () => handleManualUpdateCheck(context),
                          child: Text(
                            'Check updates',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.75),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: Colors.white.withOpacity(0.45),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopbar(BuildContext context, bool isDesktop) {
    final auth = context.watch<AuthProvider>();
    final theme = context.watch<ThemeProvider>();
    final user = auth.user;
    final isDark = theme.isDark;
    final top = isDark ? AppColors.darkSidebarTop : AppColors.lightSidebarTop;
    final mid = isDark ? AppColors.darkSidebarMid : AppColors.lightSidebarMid;
    final glassFill = Colors.white.withOpacity(0.12);
    final glassBorder = Colors.white.withOpacity(0.24);

    return Container(
      height: 68,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 20 : 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [top, mid],
        ),
        border: Border(
          bottom: BorderSide(color: Colors.white.withOpacity(0.12)),
        ),
      ),
      child: Row(
        children: [
          if (!isDesktop) ...[
            Builder(
              builder: (ctx) => InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => Scaffold.of(ctx).openDrawer(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: glassFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: glassBorder),
                  ),
                  child: const Icon(Icons.menu_rounded, size: 19, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          if (!isStudentPortal) ...[
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: glassFill,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: glassBorder),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: auth.sessions.contains(auth.session) ? auth.session : auth.sessions.first,
                  isDense: true,
                  dropdownColor: top,
                  iconEnabledColor: Colors.white,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                  items: auth.sessions
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s, style: const TextStyle(color: Colors.white)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) auth.changeSession(v);
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
          ] else ...[
            if (user?.batchMode != null) ...[
              StatusBadge(
                label: user!.batchMode!,
                variant: user.batchMode == 'Online' ? BadgeVariant.info : BadgeVariant.success,
              ),
              const SizedBox(width: 6),
            ],
            if (isDesktop) ...[
              StatusBadge(
                label: user?.studentCode ?? user?.enquiryNo ?? user?.loginName ?? 'Student',
                variant: BadgeVariant.info,
              ),
              const SizedBox(width: 8),
            ],
          ],
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: theme.toggle,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: glassFill,
                shape: BoxShape.circle,
                border: Border.all(color: glassBorder),
              ),
              child: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 17,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            offset: const Offset(0, 44),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            onSelected: (val) async {
              if (val == 'check_updates') {
                await handleManualUpdateCheck(context);
              } else if (val == 'logout') {
                await auth.logout();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(user?.roleType ?? '', style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'check_updates',
                child: Row(
                  children: [
                    Icon(Icons.system_update_alt_rounded, size: 17),
                    SizedBox(width: 8),
                    Text('Check for Updates', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 17, color: AppColors.danger),
                    SizedBox(width: 8),
                    Text('Logout', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
            child: Container(
              height: 34,
              padding: EdgeInsets.fromLTRB(4, 4, isDesktop ? 10 : 4, 4),
              decoration: BoxDecoration(
                color: glassFill,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: glassBorder),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: Colors.white,
                    child: Text(
                      _initials(user?.name ?? 'U'),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: top,
                      ),
                    ),
                  ),
                  if (isDesktop) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(
                        user?.name ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.white),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 960;
        return Scaffold(
          drawer: isDesktop ? null : Drawer(width: 270, child: _buildSidebar(context, inDrawer: true)),
          body: Row(
            children: [
              if (isDesktop) _buildSidebar(context),
              Expanded(
                child: Column(
                  children: [
                    _buildTopbar(context, isDesktop),
                    const UpdateAvailableBanner(),
                    Expanded(child: child),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SidebarTile extends StatelessWidget {
  final NavItem item;
  final bool active;
  final Color activePill;
  final Color activeText;
  final VoidCallback onTap;

  const _SidebarTile({
    required this.item,
    required this.active,
    required this.activePill,
    required this.activeText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final held = item.isHeld || SectionHold.isHeldTitle(item.label);
    return Material(
      color: active ? activePill : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: active ? activeText.withOpacity(0.12) : Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  item.icon,
                  size: 16,
                  color: active ? activeText : Colors.white.withOpacity(held ? 0.65 : 0.94),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? activeText : Colors.white.withOpacity(held ? 0.68 : 0.94),
                  ),
                ),
              ),
              if (held)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Hold',
                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

