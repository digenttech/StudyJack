import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Map<String, dynamic>> _courseWise = [];
  List<Map<String, dynamic>> _monthWise = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get('${Endpoints.reports}/course-wise'),
        ApiClient.instance.get('${Endpoints.reports}/month-wise'),
      ]);
      List<Map<String, dynamic>> asList(dynamic v) =>
          ((v is Map ? (v['rows'] ?? v['data']) : v) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        _courseWise = asList(results[0]);
        _monthWise = asList(results[1]);
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const AppLoading(label: 'Generating reports...');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FadeSlideEntrance(
            index: 0,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Course-Wise Collection Report', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  if (_courseWise.isEmpty)
                    const EmptyState(icon: Icons.bar_chart_outlined, title: 'No course revenue data yet')
                  else
                    for (final r in _courseWise) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text((r['courseName'] ?? r['name'] ?? 'Course').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('Students: ${r['studentCount'] ?? r['students'] ?? 0}'),
                        trailing: StatusBadge(label: fmtMoney(r['collected'] ?? r['totalCollected'] ?? r['total'] ?? 0), variant: BadgeVariant.success),
                      ),
                      const Divider(height: 1),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          FadeSlideEntrance(
            index: 1,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Month-Wise Collection Report', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  if (_monthWise.isEmpty)
                    const EmptyState(icon: Icons.calendar_month_outlined, title: 'No monthly collection data yet')
                  else
                    for (final m in _monthWise) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text((m['month'] ?? m['label'] ?? 'Month').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                        trailing: StatusBadge(label: fmtMoney(m['collected'] ?? m['total'] ?? m['amount'] ?? 0), variant: BadgeVariant.info),
                      ),
                      const Divider(height: 1),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
