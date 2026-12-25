import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../services/auth_provider.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/date_input_field.dart';

class BatchesScreen extends StatefulWidget {
  const BatchesScreen({super.key});

  @override
  State<BatchesScreen> createState() => _BatchesScreenState();
}

class _BatchesScreenState extends State<BatchesScreen> {
  List<Map<String, dynamic>> _batches = [];
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _days = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _slots = [];
  List<Map<String, dynamic>> _faculties = [];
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
        ApiClient.instance.get(Endpoints.batches),
        ApiClient.instance.get(Endpoints.lookups, cacheTtl: const Duration(seconds: 60)),
      ]);
      if (!mounted) return;
      final bRes = results[0];
      final lk = results[1] is Map ? results[1] as Map : {};
      setState(() {
        _batches = ((bRes is Map ? bRes['data'] : bRes) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _courses = ((lk['courses'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _days = ((lk['batchDays'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _rooms = ((lk['classRooms'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _slots = ((lk['timeSchedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _faculties = ((lk['faculties'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openBatchEditor([Map<String, dynamic>? existing]) async {
    final nameCtrl = TextEditingController(text: (existing?['name'] ?? '').toString());
    String mode = (existing?['batchMode'] ?? 'Offline').toString();
    String status = (existing?['status'] ?? 'Running').toString();
    String dayId = (existing?['batchDays']?['_id'] ?? (_days.isNotEmpty ? _days.first['_id'] : '')).toString();
    String slotId = (existing?['timeSchedule']?['_id'] ?? (_slots.isNotEmpty ? _slots.first['_id'] : '')).toString();
    String roomId = (existing?['classRoom']?['_id'] ?? (_rooms.isNotEmpty ? _rooms.first['_id'] : '')).toString();
    String facId = (existing?['faculty']?['_id'] ?? '').toString();
    String startDate = existing?['startDate'] != null ? existing!['startDate'].toString().substring(0, 10) : toInputDate();
    String endDate = existing?['endDate'] != null
        ? existing!['endDate'].toString().substring(0, 10)
        : toInputDate(DateTime.now().add(const Duration(days: 90)));
    final selectedCourses = ((existing?['courses'] as List?) ?? [])
        .map((c) => c is Map ? (c['_id'] ?? c['id']).toString() : c.toString())
        .toList();
    bool saving = false;

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: existing == null ? 'Create Batch' : 'Edit Batch',
          subtitle: existing == null ? 'Configure schedule, room & courses' : (existing['name'] ?? '').toString(),
          icon: Icons.calendar_today_outlined,
          maxWidth: 520,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (selectedCourses.isEmpty) {
                        showToast(context, 'Please select at least one course for this batch', isError: true);
                        return;
                      }
                      setLocal(() => saving = true);
                      final payload = {
                        'name': nameCtrl.text.trim(),
                        'batchMode': mode,
                        'status': status,
                        'batchDays': dayId,
                        'timeSchedule': slotId,
                        'classRoom': roomId,
                        'faculty': facId,
                        'courses': selectedCourses,
                        'startDate': startDate,
                        'endDate': endDate,
                      };
                      try {
                        if (existing == null) {
                          await ApiClient.instance.post(Endpoints.batches, payload);
                        } else {
                          await ApiClient.instance.put('${Endpoints.batches}/${existing['_id'] ?? existing['id']}', payload);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showToast(context, 'Batch saved');
                          _load();
                        }
                      } catch (e) {
                        if (mounted) showToast(context, e.toString(), isError: true);
                      } finally {
                        if (ctx.mounted) setLocal(() => saving = false);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Batch'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Batch Name (auto if blank)')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: mode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Batch Mode *'),
                items: const [
                  DropdownMenuItem(value: 'Offline', child: Text('Offline Batch')),
                  DropdownMenuItem(value: 'Online', child: Text('Online Batch')),
                ],
                onChanged: (v) => setLocal(() => mode = v ?? 'Offline'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _days.any((d) => d['_id'] == dayId) ? dayId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Batch Days *'),
                items: _days.map((d) => DropdownMenuItem(value: d['_id'].toString(), child: Text((d['name'] ?? '').toString(), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setLocal(() => dayId = v ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _slots.any((s) => s['_id'] == slotId) ? slotId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Time Slot *'),
                items: _slots.map((s) => DropdownMenuItem(value: s['_id'].toString(), child: Text((s['label'] ?? '').toString(), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setLocal(() => slotId = v ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _rooms.any((r) => r['_id'] == roomId) ? roomId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Class Room *'),
                items: _rooms.map((r) => DropdownMenuItem(value: r['_id'].toString(), child: Text((r['name'] ?? '').toString(), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setLocal(() => roomId = v ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _faculties.any((f) => f['_id'] == facId) ? facId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Faculty'),
                items: _faculties.map((f) => DropdownMenuItem(value: f['_id'].toString(), child: Text((f['name'] ?? '').toString(), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setLocal(() => facId = v ?? ''),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: DateInputField(label: 'Start Date', value: startDate, onChanged: (v) => setLocal(() => startDate = v))),
                  const SizedBox(width: 10),
                  Expanded(child: DateInputField(label: 'End Date', value: endDate, onChanged: (v) => setLocal(() => endDate = v))),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: null,
                isExpanded: true,
                decoration: InputDecoration(labelText: 'Courses * (${selectedCourses.length} selected)'),
                items: _courses
                    .map((c) => DropdownMenuItem(value: c['_id'].toString(), child: Text((c['name'] ?? '').toString(), overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (id) {
                  if (id == null || selectedCourses.contains(id)) return;
                  setLocal(() => selectedCourses.add(id));
                },
              ),
              if (selectedCourses.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: selectedCourses.map((id) {
                    final label = _courses.firstWhere((c) => c['_id'] == id, orElse: () => {'name': id})['name'].toString();
                    return Chip(
                      label: Text(label),
                      onDeleted: () => setLocal(() => selectedCourses.remove(id)),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFaculty = context.watch<AuthProvider>().user?.isFaculty ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isFaculty ? 'My Batches (${_batches.length})' : 'Batches (${_batches.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                ),
              ),
              if (!isFaculty) ...[
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () => _openBatchEditor(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Create Batch'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading batches...')
                : _batches.isEmpty
                    ? const EmptyState(
                        icon: Icons.calendar_today_outlined,
                        title: 'No batches created yet',
                        subtitle: 'Create a batch to organize schedules, rooms, and students.',
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: _batches.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final b = _batches[i];
                            final courseNames = ((b['courses'] as List?) ?? [])
                                .map((c) => c is Map ? c['name'] : c)
                                .where((e) => e != null)
                                .join(', ');
                            return FadeSlideEntrance(
                              index: i,
                              child: AppCard(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              Text((b['name'] ?? '').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                              StatusBadge(
                                                label: (b['batchMode'] ?? 'Offline').toString(),
                                                variant: b['batchMode'] == 'Online' ? BadgeVariant.info : BadgeVariant.success,
                                              ),
                                              StatusBadge(
                                                label: (b['status'] ?? 'Running').toString(),
                                                variant: b['status'] == 'Running' ? BadgeVariant.success : BadgeVariant.warning,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            'Courses: ${courseNames.isEmpty ? '—' : courseNames} · ${b['batchDays']?['name'] ?? '—'} · ${b['timeSchedule']?['label'] ?? '—'}',
                                            style: const TextStyle(fontSize: 12.5, height: 1.35),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Room: ${b['classRoom']?['name'] ?? '—'} · Faculty: ${b['faculty']?['name'] ?? '—'} · Students: ${((b['students'] as List?) ?? []).length}',
                                            style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!isFaculty) ...[
                                      const SizedBox(width: 8),
                                      OutlinedButton(
                                        onPressed: () => _openBatchEditor(b),
                                        child: const Text('Edit'),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
