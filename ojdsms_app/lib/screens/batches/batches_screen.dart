import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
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

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'Create Batch' : 'Edit Batch: ${existing['name']}'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Batch Name (auto if blank)')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: mode,
                    decoration: const InputDecoration(labelText: 'Batch Mode *'),
                    items: const [
                      DropdownMenuItem(value: 'Offline', child: Text('Offline Batch')),
                      DropdownMenuItem(value: 'Online', child: Text('Online Batch')),
                    ],
                    onChanged: (v) => setLocal(() => mode = v ?? 'Offline'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _days.any((d) => d['_id'] == dayId) ? dayId : null,
                    decoration: const InputDecoration(labelText: 'Batch Days *'),
                    items: _days.map((d) => DropdownMenuItem(value: d['_id'].toString(), child: Text((d['name'] ?? '').toString()))).toList(),
                    onChanged: (v) => setLocal(() => dayId = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _slots.any((s) => s['_id'] == slotId) ? slotId : null,
                    decoration: const InputDecoration(labelText: 'Time Slot *'),
                    items: _slots.map((s) => DropdownMenuItem(value: s['_id'].toString(), child: Text((s['label'] ?? '').toString()))).toList(),
                    onChanged: (v) => setLocal(() => slotId = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _rooms.any((r) => r['_id'] == roomId) ? roomId : null,
                    decoration: const InputDecoration(labelText: 'Class Room *'),
                    items: _rooms.map((r) => DropdownMenuItem(value: r['_id'].toString(), child: Text((r['name'] ?? '').toString()))).toList(),
                    onChanged: (v) => setLocal(() => roomId = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _faculties.any((f) => f['_id'] == facId) ? facId : null,
                    decoration: const InputDecoration(labelText: 'Faculty'),
                    items: _faculties.map((f) => DropdownMenuItem(value: f['_id'].toString(), child: Text((f['name'] ?? '').toString()))).toList(),
                    onChanged: (v) => setLocal(() => facId = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: DateInputField(label: 'Start Date', value: startDate, onChanged: (v) => setLocal(() => startDate = v))),
                      const SizedBox(width: 8),
                      Expanded(child: DateInputField(label: 'End Date', value: endDate, onChanged: (v) => setLocal(() => endDate = v))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: null,
                    decoration: InputDecoration(labelText: 'Courses * (${selectedCourses.length} selected)'),
                    items: _courses
                        .map((c) => DropdownMenuItem(value: c['_id'].toString(), child: Text((c['name'] ?? '').toString())))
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
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ElevatedButton(
              onPressed: () async {
                if (selectedCourses.isEmpty) {
                  showToast(context, 'Please select at least one course for this batch', isError: true);
                  return;
                }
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
                  Navigator.pop(ctx);
                  showToast(context, 'Batch saved');
                  _load();
                } catch (e) {
                  showToast(context, e.toString(), isError: true);
                }
              },
              child: const Text('Save Batch'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Batches (${_batches.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ElevatedButton.icon(
                onPressed: () => _openBatchEditor(),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Create Batch'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading()
                : _batches.isEmpty
                    ? const EmptyState(icon: Icons.calendar_today_outlined, title: 'No batches created yet')
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: _batches.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final b = _batches[i];
                            final courseNames = ((b['courses'] as List?) ?? []).map((c) => c is Map ? c['name'] : c).where((e) => e != null).join(', ');
                            return AppCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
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
                                        const SizedBox(height: 4),
                                        Text(
                                          'Courses: ${courseNames.isEmpty ? '—' : courseNames} · ${b['batchDays']?['name'] ?? '—'} · ${b['timeSchedule']?['label'] ?? '—'}',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                        Text(
                                          'Room: ${b['classRoom']?['name'] ?? '—'} · Faculty: ${b['faculty']?['name'] ?? '—'} · Students: ${((b['students'] as List?) ?? []).length}',
                                          style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                                        ),
                                      ],
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => _openBatchEditor(b),
                                    child: const Text('Edit'),
                                  ),
                                ],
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

