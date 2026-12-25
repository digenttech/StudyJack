import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';

/// Mirrors client/src/pages/StudentDashboardPage.jsx:
/// - Dashboard hero banner ONLY on Overview tab
/// - `Paid` badge when totalActualFee == 0 (no `0% paid`)
/// - In Courses & Batches: Batches shown FIRST above Enrolled Courses + English empty state
/// - Safe ₹0 checkout guard
class StudentDashboardScreen extends StatefulWidget {
  final String activeTab; // overview | academics | fees | attendance | exams | profile
  final ValueChanged<String> onTabChanged;

  const StudentDashboardScreen({
    super.key,
    required this.activeTab,
    required this.onTabChanged,
  });

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.instance.get(
        '${Endpoints.studentPortal}/dashboard',
        cacheTtl: const Duration(seconds: 20),
        forceRefresh: force,
      );
      if (mounted && res is Map) {
        setState(() => _data = Map<String, dynamic>.from(res));
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) return const AppLoading(label: 'Loading student portal...');
    if (_error != null && _data == null) {
      return Center(
        child: EmptyState(
          icon: Icons.error_outline,
          title: 'Could not load student portal',
          subtitle: _error!,
          action: ElevatedButton(onPressed: () => _load(force: true), child: const Text('Retry')),
        ),
      );
    }

    final d = _data ?? {};
    final student = Map<String, dynamic>.from((d['student'] as Map?) ?? {});
    final feeSummary = Map<String, dynamic>.from((d['feeSummary'] as Map?) ?? {});
    final batches = ((d['batches'] as List?) ?? []).cast<Map>();
    final courses = ((d['courseSchedules'] as List?) ?? []).cast<Map>();
    final catalog = ((d['allCourses'] as List?) ?? []).cast<Map>();
    final payments = ((d['feePayments'] as List?) ?? []).cast<Map>();
    final attendance = Map<String, dynamic>.from((d['attendance'] as Map?) ?? {});
    final attSummary = Map<String, dynamic>.from((attendance['summary'] as Map?) ?? {});
    final attEntries = ((attendance['entries'] as List?) ?? []).cast<Map>();
    final examSummary = Map<String, dynamic>.from((d['examSummary'] as Map?) ?? {});
    final exams = ((d['examSchedules'] as List?) ?? []).cast<Map>();

    final totalActualFee = num.tryParse('${feeSummary['totalActualFee'] ?? 0}') ?? 0;
    final totalOutstanding = num.tryParse('${feeSummary['totalOutstanding'] ?? 0}') ?? 0;
    final isAllPaid = totalActualFee == 0 || totalOutstanding == 0;

    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (widget.activeTab == 'overview') ...[
            FadeSlideEntrance(index: 0, child: _buildHero(student, courses.length, batches.length, isAllPaid)),
            const SizedBox(height: 16),
            _buildOverview(feeSummary, attSummary, examSummary, courses, batches, payments, isAllPaid),
          ] else if (widget.activeTab == 'academics')
            FadeSlideEntrance(index: 0, child: _buildAcademics(batches, courses, catalog))
          else if (widget.activeTab == 'fees')
            FadeSlideEntrance(index: 0, child: _buildFees(feeSummary, payments, isAllPaid))
          else if (widget.activeTab == 'attendance')
            FadeSlideEntrance(index: 0, child: _buildAttendance(attSummary, attEntries))
          else if (widget.activeTab == 'exams')
            FadeSlideEntrance(index: 0, child: _buildExams(exams))
          else
            FadeSlideEntrance(index: 0, child: _buildProfile(student)),
        ],
      ),
    );
  }

  Widget _buildHero(Map<String, dynamic> student, int courseCount, int batchCount, bool isAllPaid) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: isDark
              ? const [AppColors.darkHeroStart, AppColors.darkHeroMid, AppColors.darkHeroEnd]
              : const [AppColors.lightHeroStart, AppColors.lightHeroMid, AppColors.lightHeroEnd],
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 14,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.32)),
                ),
                alignment: Alignment.center,
                child: Text(
                  (student['name'] ?? 'S').toString().isNotEmpty ? (student['name']).toString()[0].toUpperCase() : 'S',
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Welcome, ${student['name'] ?? 'Student'}', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(
                    '${student['studentCode'] ?? ''} · ${student['batchMode'] ?? 'Offline'} Student · Session ${student['session'] ?? ''}',
                    style: TextStyle(color: Colors.white.withOpacity(0.84), fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HeroChip('Courses', '$courseCount'),
              _HeroChip('Batches', '$batchCount'),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: isAllPaid ? const Color(0x4010B981) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isAllPaid ? 'All Fees Paid' : 'Pay Fee Online',
                  style: TextStyle(
                    color: isAllPaid ? Colors.white : AppColors.lightSidebarTop,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(
    Map<String, dynamic> feeSummary,
    Map<String, dynamic> attSummary,
    Map<String, dynamic> examSummary,
    List<Map> courses,
    List<Map> batches,
    List<Map> payments,
    bool isAllPaid,
  ) {
    final totalActualFee = num.tryParse('${feeSummary['totalActualFee'] ?? 0}') ?? 0;
    return Column(
      children: [
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.of(context).size.width >= 900 ? 4 : 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 102,
          ),
          children: [
            FadeSlideEntrance(
              index: 1,
              child: KpiCard(value: fmtMoney(totalActualFee), label: 'Total Course Fee', icon: Icons.receipt_long_outlined, onTap: () => widget.onTabChanged('fees')),
            ),
            FadeSlideEntrance(
              index: 2,
              child: KpiCard(
                value: isAllPaid && totalActualFee == 0 ? 'Paid' : fmtMoney(feeSummary['totalFeePaid']),
                label: isAllPaid ? 'Fee Status: Paid' : 'Total Fee Paid',
                icon: Icons.check_circle_outline,
                onTap: () => widget.onTabChanged('fees'),
              ),
            ),
            FadeSlideEntrance(
              index: 3,
              child: KpiCard(value: '${attSummary['percentage'] ?? 0}%', label: 'Attendance', icon: Icons.fact_check_outlined, onTap: () => widget.onTabChanged('attendance')),
            ),
            FadeSlideEntrance(
              index: 4,
              child: KpiCard(value: '${examSummary['completedCount'] ?? 0} / ${examSummary['totalScheduled'] ?? 0}', label: 'Exams Completed', icon: Icons.workspace_premium_outlined, onTap: () => widget.onTabChanged('exams')),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('My Batches (${batches.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  TextButton(onPressed: () => widget.onTabChanged('academics'), child: const Text('View Details')),
                ],
              ),
              const SizedBox(height: 8),
              if (batches.isEmpty)
                const EmptyState(
                  icon: Icons.calendar_today_outlined,
                  title: 'Classes Not Started',
                  subtitle: 'Your classes have not started yet — your batch has not been scheduled.',
                )
              else
                for (final bItem in batches) _batchTile(bItem),
            ],
          ),
        ),
      ],
    );
  }

  // Batches ALWAYS shown FIRST above Enrolled Courses & Catalog!
  Widget _buildAcademics(List<Map> batches, List<Map> courses, List<Map> catalog) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'My Batches & Syllabus Progress (${batches.length})',
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (batches.isEmpty) ...[
                    const SizedBox(width: 8),
                    const StatusBadge(label: 'Classes Not Started', variant: BadgeVariant.warning),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (batches.isEmpty)
                const EmptyState(
                  icon: Icons.calendar_today_outlined,
                  title: 'Batch Not Scheduled Yet',
                  subtitle: 'Your classes have not started yet — your batch has not been scheduled. Class timings and details will appear here once your batch is scheduled.',
                )
              else
                for (final bItem in batches) _batchTile(bItem),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('My Enrolled Courses (${courses.length})', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (courses.isEmpty)
                const EmptyState(icon: Icons.menu_book_outlined, title: 'No courses assigned yet')
              else
                for (final cs in courses) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text((cs['courseName'] ?? '').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                              Text('${cs['duration'] ?? ''} · Paid: ${fmtMoney(cs['totalAmountPaid'])} · Due: ${fmtMoney(cs['outstandingAmt'])}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                            ],
                          ),
                        ),
                        StatusBadge(
                          label: (num.tryParse('${cs['actualFee'] ?? 0}') ?? 0) == 0 || (num.tryParse('${cs['outstandingAmt'] ?? 0}') ?? 0) == 0
                              ? 'Paid'
                              : 'Enrolled',
                          variant: BadgeVariant.success,
                        ),
                      ],
                    ),
                  ),
                ],
            ],
          ),
        ),
        if (catalog.isNotEmpty) ...[
          const SizedBox(height: 14),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Courses by Category (${catalog.length})', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                for (final c in catalog) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text((c['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${c['category'] ?? 'General'} · ${c['duration'] ?? ''} · ${fmtMoney(c['actualFee'] ?? c['fee'] ?? 0)}'),
                    trailing: c['isEnrolled'] == true
                        ? const StatusBadge(label: 'Enrolled', variant: BadgeVariant.success)
                        : const StatusBadge(label: 'Explore', variant: BadgeVariant.info),
                  ),
                  const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _batchTile(Map bItem) {
    final b = (bItem['batch'] as Map?) ?? {};
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text((b['name'] ?? 'Batch').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              StatusBadge(label: '${b['batchMode'] ?? 'Offline'} Batch', variant: BadgeVariant.success),
              StatusBadge(label: '${b['status'] ?? 'Running'}', variant: BadgeVariant.info),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${b['batchDays']?['name'] ?? '—'} · ${b['timeSchedule']?['label'] ?? '—'} · Room: ${b['classRoom']?['name'] ?? '—'} · Faculty: ${b['faculty']?['name'] ?? 'TBA'}',
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
          ),
        ],
      ),
    );
  }

  Widget _buildFees(Map<String, dynamic> feeSummary, List<Map> payments, bool isAllPaid) {
    return Column(
      children: [
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Fee Summary', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('Total: ${fmtMoney(feeSummary['totalActualFee'])} · Paid: ${fmtMoney(feeSummary['totalFeePaid'])} · Due: ${fmtMoney(feeSummary['totalOutstanding'])}'),
                  ],
                ),
              ),
              if (isAllPaid)
                const StatusBadge(label: 'Paid · No Payment Due', variant: BadgeVariant.success)
              else
                const StatusBadge(label: 'Due Pending', variant: BadgeVariant.warning),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (payments.isEmpty)
          const EmptyState(icon: Icons.receipt_long_outlined, title: 'No fee payments recorded yet')
        else
          for (final p in payments) ...[
            AppCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${p['receiptNo'] ?? '—'} · ${p['feeType'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${p['courseName'] ?? ''} · ${fmtDate(p['receivedDate'])}'),
                trailing: StatusBadge(label: fmtMoney(p['totalAmount']), variant: BadgeVariant.success),
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _buildAttendance(Map<String, dynamic> summary, List<Map> entries) {
    return Column(
      children: [
        AppCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MiniStat('Percent', '${summary['percentage'] ?? 0}%'),
              _MiniStat('Present', '${summary['present'] ?? 0}'),
              _MiniStat('Lab', '${summary['lab'] ?? 0}'),
              _MiniStat('Absent', '${summary['absent'] ?? 0}'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          const EmptyState(icon: Icons.fact_check_outlined, title: 'No attendance records yet')
        else
          for (final e in entries) ...[
            AppCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fmtDate(e['date']), style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${e['batchName'] ?? '—'}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                    ],
                  ),
                  StatusBadge(
                    label: '${e['status'] ?? ''}',
                    variant: e['status'] == 'Present'
                        ? BadgeVariant.success
                        : e['status'] == 'Absent'
                            ? BadgeVariant.danger
                            : BadgeVariant.info,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _buildExams(List<Map> exams) {
    if (exams.isEmpty) return const EmptyState(icon: Icons.workspace_premium_outlined, title: 'No exams scheduled yet');
    return Column(
      children: [
        for (final ex in exams) ...[
          AppCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${ex['courseName'] ?? 'Exam'} (Sem ${ex['semester'] ?? 1})', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${fmtDate(ex['examDate'])} · ${ex['examTime'] ?? ''}'),
              trailing: StatusBadge(label: '${ex['statusLabel'] ?? 'Scheduled'}', variant: ex['isCompleted'] == true ? BadgeVariant.success : BadgeVariant.info),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildProfile(Map<String, dynamic> student) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('My Profile', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          _ProfileRow('Name', student['name']),
          _ProfileRow('Student Code', student['studentCode']),
          _ProfileRow('Login ID', student['loginName']),
          _ProfileRow('Batch Mode', student['batchMode']),
          _ProfileRow('Father Name', student['fatherName']),
          _ProfileRow('Mobile', student['mobile']),
          _ProfileRow('Email', student['email']),
          _ProfileRow('Admission Date', fmtDate(student['admissionDate'])),
          _ProfileRow('Address', student['addressLine1']),
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final String label;
  final String value;
  const _HeroChip(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.22)),
      ),
      child: Column(
        children: [
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 10.5)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      ],
    );
  }
}

class _ProfileRow extends StatelessWidget {
  final String label;
  final dynamic value;
  const _ProfileRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(width: 130, child: Text(label, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13))),
          Expanded(child: Text((value ?? '—').toString().isEmpty ? '—' : value.toString(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
        ],
      ),
    );
  }
}

