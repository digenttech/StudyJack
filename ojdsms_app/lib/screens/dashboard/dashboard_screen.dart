import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../services/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';

class DashboardScreen extends StatefulWidget {
  final ValueChanged<String> onNavigate;
  const DashboardScreen({super.key, required this.onNavigate});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic> _stats = {};
  bool _loading = true;
  String? _error;
  String _lastSession = '';

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.instance.get(
        Endpoints.dashboard,
        query: {'full': '1'},
        cacheTtl: const Duration(seconds: 20),
        forceRefresh: force,
      );
      if (mounted && res is Map) {
        setState(() => _stats = Map<String, dynamic>.from(res));
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.watch<AuthProvider>().session;
    if (_lastSession != session) {
      _lastSession = session;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(force: true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_loading && _stats.isEmpty) return const AppLoading(label: 'Loading overview...');
    if (_error != null && _stats.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.error_outline,
          title: 'Failed to load dashboard',
          subtitle: _error!,
          action: ElevatedButton(onPressed: () => _load(force: true), child: const Text('Retry')),
        ),
      );
    }

    final batches = ((_stats['runningBatchesList'] as List?) ?? []).cast<Map>();
    final payments = ((_stats['recentPayments'] as List?) ?? []).cast<Map>();

    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          final kpiCols = constraints.maxWidth >= 1120
              ? 5
              : constraints.maxWidth >= 700
                  ? 3
                  : 2;

          return ListView(
            padding: EdgeInsets.fromLTRB(wide ? 18 : 12, 12, wide ? 18 : 12, 18),
            children: [
              // Compact Deep-Ocean Hero Overview Card
              FadeSlideEntrance(
                index: 0,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? 18 : 14,
                    vertical: wide ? 14 : 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? const [AppColors.darkHeroStart, AppColors.darkHeroMid, AppColors.darkHeroEnd]
                          : const [AppColors.lightHeroStart, AppColors.lightHeroMid, AppColors.lightHeroEnd],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (isDark ? Colors.black : AppColors.lightHeroStart).withValues(alpha: 0.2),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SESSION ${auth.session} · ${(user?.centreName ?? 'ALL CENTRES').toUpperCase()}',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.76),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Operations & Academic Overview',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          _HeroActionPill(
                            label: 'New Enquiry',
                            icon: Icons.add,
                            filled: false,
                            onTap: () => widget.onNavigate('enquiries'),
                          ),
                          const SizedBox(width: 8),
                          _HeroActionPill(
                            label: 'Collect Fee',
                            icon: Icons.add,
                            filled: true,
                            onTap: () => widget.onNavigate('fees'),
                          ),
                        ],
                      )
                    else
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SESSION ${auth.session} · ${(user?.centreName ?? 'ALL CENTRES').toUpperCase()}',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.76),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.9,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Operations & Academic Overview',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _HeroActionPill(
                                label: 'New Enquiry',
                                icon: Icons.add,
                                filled: false,
                                onTap: () => widget.onNavigate('enquiries'),
                              ),
                              _HeroActionPill(
                                label: 'Collect Fee',
                                icon: Icons.add,
                                filled: true,
                                onTap: () => widget.onNavigate('fees'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    if (wide)
                      Row(
                        children: [
                          Expanded(child: _HeroMetric(label: "Today's Fee Collection", value: fmtMoney(_stats['todayCollection']), icon: Icons.account_balance_wallet_outlined)),
                          const SizedBox(width: 10),
                          Expanded(child: _HeroMetric(label: 'Session Total Collection', value: fmtMoney(_stats['totalCollection']), icon: Icons.trending_up_rounded)),
                          const SizedBox(width: 10),
                          Expanded(child: _HeroMetric(label: 'Due Fee Accounts', value: '${_stats['pendingFeeStudents'] ?? 0}', icon: Icons.receipt_long_outlined)),
                        ],
                      )
                    else
                      Column(
                        children: [
                          _HeroMetric(label: "Today's Fee Collection", value: fmtMoney(_stats['todayCollection']), icon: Icons.account_balance_wallet_outlined),
                          const SizedBox(height: 8),
                          _HeroMetric(label: 'Session Total Collection', value: fmtMoney(_stats['totalCollection']), icon: Icons.trending_up_rounded),
                          const SizedBox(height: 8),
                          _HeroMetric(label: 'Due Fee Accounts', value: '${_stats['pendingFeeStudents'] ?? 0}', icon: Icons.receipt_long_outlined),
                        ],
                      ),
                  ],
                ),
              ),
              ),
              const SizedBox(height: 12),

              // Compact KPI Grid (5-col desktop / 3-col tablet / 2-col mobile)
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: kpiCols,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: wide ? 104 : 100,
                ),
                children: [
                  FadeSlideEntrance(
                    index: 1,
                    child: KpiCard(
                      value: '${_stats['students'] ?? 0}',
                      label: 'Active Students',
                      icon: Icons.people_outline_rounded,
                      onTap: () => widget.onNavigate('students'),
                    ),
                  ),
                  FadeSlideEntrance(
                    index: 2,
                    child: KpiCard(
                      value: '${_stats['enquiries'] ?? 0}',
                      label: 'Open Enquiries',
                      icon: Icons.person_add_alt_1_outlined,
                      onTap: () => widget.onNavigate('enquiries'),
                    ),
                  ),
                  FadeSlideEntrance(
                    index: 3,
                    child: KpiCard(
                      value: '${_stats['batches'] ?? 0}',
                      label: 'Running Batches',
                      icon: Icons.calendar_today_outlined,
                      onTap: () => widget.onNavigate('batches'),
                    ),
                  ),
                  FadeSlideEntrance(
                    index: 4,
                    child: KpiCard(
                      value: '${_stats['attendanceMarkedToday'] ?? 0}',
                      label: 'Attendance Today',
                      icon: Icons.fact_check_outlined,
                    ),
                  ),
                  FadeSlideEntrance(
                    index: 5,
                    child: KpiCard(
                      value: '${_stats['examsScheduled'] ?? 0}',
                      label: 'Active Exams',
                      icon: Icons.workspace_premium_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2-Column Panels
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: FadeSlideEntrance(
                        index: 6,
                        child: _RunningBatchesPanel(batches: batches, onViewAll: () => widget.onNavigate('batches')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FadeSlideEntrance(
                        index: 7,
                        child: _RecentReceiptsPanel(payments: payments, onViewAll: () => widget.onNavigate('fees')),
                      ),
                    ),
                  ],
                )
              else ...[
                FadeSlideEntrance(
                  index: 6,
                  child: _RunningBatchesPanel(batches: batches, onViewAll: () => widget.onNavigate('batches')),
                ),
                const SizedBox(height: 12),
                FadeSlideEntrance(
                  index: 7,
                  child: _RecentReceiptsPanel(payments: payments, onViewAll: () => widget.onNavigate('fees')),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _HeroActionPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;

  const _HeroActionPill({
    required this.label,
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedPressable(
      borderRadius: BorderRadius.circular(999),
      pressedScale: 0.95,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: filled ? const Color(0xFFF8FAFC) : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: filled ? Colors.transparent : Colors.white.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: filled ? AppColors.lightSidebarTop : Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: filled ? AppColors.lightSidebarTop : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _HeroMetric({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.18)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 11),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.16), shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 17),
          ),
        ],
      ),
    );
  }
}

class _RunningBatchesPanel extends StatelessWidget {
  final List<Map> batches;
  final VoidCallback onViewAll;
  const _RunningBatchesPanel({required this.batches, required this.onViewAll});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Running Batches', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                  Text('${batches.length} batches in progress', style: TextStyle(fontSize: 12, color: isDark ? AppColors.darkMuted : AppColors.lightMuted)),
                ],
              ),
              TextButton(onPressed: onViewAll, child: const Text('View all →')),
            ],
          ),
          const SizedBox(height: 10),
          if (batches.isEmpty)
            const EmptyState(icon: Icons.calendar_today_outlined, title: 'No running batches')
          else
            for (final b in batches.take(6)) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: primary.withOpacity(0.12),
                      child: Text(
                        (b['name'] ?? 'B').toString().isNotEmpty ? (b['name']).toString()[0].toUpperCase() : 'B',
                        style: TextStyle(color: primary, fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((b['name'] ?? '—').toString(), style: TextStyle(fontWeight: FontWeight.w700, color: primary)),
                          Text(
                            '${b['batchDays']?['name'] ?? '—'} · ${b['timeSchedule']?['label'] ?? '—'}',
                            style: TextStyle(fontSize: 12, color: isDark ? AppColors.darkMuted : AppColors.lightMuted),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: '${((b['students'] as List?) ?? []).length}',
                      variant: BadgeVariant.neutral,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
            ],
        ],
      ),
    );
  }
}

class _RecentReceiptsPanel extends StatelessWidget {
  final List<Map> payments;
  final VoidCallback onViewAll;
  const _RecentReceiptsPanel({required this.payments, required this.onViewAll});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Recent Fee Receipts', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                  Text('Latest payments collected', style: TextStyle(fontSize: 12, color: isDark ? AppColors.darkMuted : AppColors.lightMuted)),
                ],
              ),
              TextButton(onPressed: onViewAll, child: const Text('All receipts →')),
            ],
          ),
          const SizedBox(height: 10),
          if (payments.isEmpty)
            const EmptyState(icon: Icons.receipt_long_outlined, title: 'No receipts recorded yet')
          else
            for (final p in payments.take(6)) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: isDark ? AppColors.darkRaised : AppColors.lightRaised,
                      child: Text(
                        (p['studentName'] ?? 'S').toString().isNotEmpty ? (p['studentName']).toString()[0].toUpperCase() : 'S',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((p['receiptNo'] ?? '—').toString(), style: TextStyle(fontWeight: FontWeight.w700, color: primary, fontSize: 13)),
                          Text((p['studentName'] ?? '—').toString(), style: const TextStyle(fontSize: 12.5)),
                        ],
                      ),
                    ),
                    StatusBadge(label: fmtMoney(p['totalAmount']), variant: BadgeVariant.success),
                  ],
                ),
              ),
              Divider(height: 1, color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
            ],
        ],
      ),
    );
  }
}

