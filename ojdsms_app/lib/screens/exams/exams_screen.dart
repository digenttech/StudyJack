import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  List<Map<String, dynamic>> _schedules = [];
  List<Map<String, dynamic>> _questions = [];
  List<Map<String, dynamic>> _results = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get(Endpoints.exams),
        ApiClient.instance.get(Endpoints.questions),
        ApiClient.instance.get(Endpoints.results),
      ]);
      List<Map<String, dynamic>> asList(dynamic v) =>
          ((v is Map ? v['data'] : v) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        _schedules = asList(results[0]);
        _questions = asList(results[1]);
        _results = asList(results[2]);
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        children: [
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Schedules (${_schedules.length})'),
              Tab(text: 'Questions (${_questions.length})'),
              Tab(text: 'Results (${_results.length})'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading exams...')
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _schedules.isEmpty
                          ? const EmptyState(icon: Icons.event_note_outlined, title: 'No exams scheduled')
                          : ListView.separated(
                              itemCount: _schedules.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final s = _schedules[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${s['studentName'] ?? ''} · ${s['courseName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                      subtitle: Text('${fmtDate(s['examDate'])} · ${s['examTime'] ?? ''} · Sem ${s['semester'] ?? 1}'),
                                      trailing: StatusBadge(
                                        label: s['isCompleted'] == true ? 'Completed' : (s['isActive'] == true ? 'Active' : 'Scheduled'),
                                        variant: s['isCompleted'] == true ? BadgeVariant.success : BadgeVariant.info,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                      _questions.isEmpty
                          ? const EmptyState(icon: Icons.quiz_outlined, title: 'Question bank is empty')
                          : ListView.separated(
                              itemCount: _questions.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final q = _questions[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text((q['text'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 4),
                                        Text('Correct: Option ${q['correctOption']} · Marks: ${q['marks'] ?? 1}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                      _results.isEmpty
                          ? const EmptyState(icon: Icons.workspace_premium_outlined, title: 'No exam results yet')
                          : ListView.separated(
                              itemCount: _results.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final r = _results[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${r['studentName'] ?? ''} (${r['studentCode'] ?? ''})', style: const TextStyle(fontWeight: FontWeight.w800)),
                                      subtitle: Text('${r['courseName'] ?? ''} · ${r['marksObtained'] ?? 0}/${r['totalMarks'] ?? 0}'),
                                      trailing: StatusBadge(label: '${r['percentage'] ?? 0}%', variant: BadgeVariant.success),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
