import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../services/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/date_input_field.dart';

const _slotFallbackColors = <Color>[
  Color(0xFF00A5E9),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFFEF4444),
  Color(0xFF14B8A6),
  Color(0xFF3B82F6),
];

Color _resolveSlotColor(dynamic faculty) {
  final raw = (faculty is Map ? (faculty['backColor'] ?? '') : '').toString().trim();
  final match = RegExp(r'^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$').firstMatch(raw);
  if (match != null) {
    var hex = match.group(1)!;
    if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
    final value = int.tryParse('FF$hex', radix: 16);
    if (value != null) return Color(value);
  }
  final seed = (faculty is Map ? (faculty['_id'] ?? faculty['name'] ?? '') : '').toString();
  var hash = 0;
  for (final code in seed.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return _slotFallbackColors[hash % _slotFallbackColors.length];
}

String _formatTime12h(TimeOfDay t) {
  final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  final mm = t.minute.toString().padLeft(2, '0');
  final suffix = t.period == DayPeriod.am ? 'AM' : 'PM';
  return '${hour.toString().padLeft(2, '0')}:$mm $suffix';
}

class BatchesScreen extends StatefulWidget {
  final int initialTab;
  const BatchesScreen({super.key, this.initialTab = 0});

  @override
  State<BatchesScreen> createState() => _BatchesScreenState();
}

class _BatchesScreenState extends State<BatchesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabs;
  List<Map<String, dynamic>> _batches = [];
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _days = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _slots = [];
  List<Map<String, dynamic>> _faculties = [];
  Map<String, dynamic> _timetable = {'days': [], 'rooms': [], 'slots': [], 'batches': []};
  bool _loading = true;
  String _statusFilter = 'ALL';
  String _ttDayFilter = '';
  String _ttFacultyFilter = '';
  bool _busyDefaults = false;

  // Quick add controllers for Setup tab
  final _dayNameCtrl = TextEditingController();
  final _roomNameCtrl = TextEditingController();
  final _slotLabelCtrl = TextEditingController();
  TimeOfDay _slotStart = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _slotEnd = const TimeOfDay(hour: 11, minute: 0);
  String _setupBusy = '';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this, initialIndex: widget.initialTab.clamp(0, 2));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _dayNameCtrl.dispose();
    _roomNameCtrl.dispose();
    _slotLabelCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _asList(dynamic raw) {
    final list = raw is Map ? (raw['data'] ?? raw['items'] ?? []) : raw;
    if (list is! List) return [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get(Endpoints.batches),
        ApiClient.instance.get('${Endpoints.batches}/timetable'),
        ApiClient.instance.get(Endpoints.batchDays),
        ApiClient.instance.get(Endpoints.classRooms),
        ApiClient.instance.get(Endpoints.timeSchedules),
        ApiClient.instance.get(Endpoints.lookups, cacheTtl: const Duration(seconds: 60)),
      ]);
      if (!mounted) return;
      final lk = results[5] is Map ? results[5] as Map : {};
      setState(() {
        _batches = _asList(results[0]);
        _timetable = results[1] is Map
            ? Map<String, dynamic>.from(results[1] as Map)
            : {'days': [], 'rooms': [], 'slots': [], 'batches': []};
        _days = _asList(results[2]);
        _rooms = _asList(results[3]);
        _slots = _asList(results[4]);
        _courses = ((lk['courses'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _faculties = ((lk['faculties'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setupDefaults() async {
    setState(() => _busyDefaults = true);
    try {
      final res = await ApiClient.instance.post('${Endpoints.batches}/setup-defaults', {});
      final created = (res is Map && res['created'] is Map) ? res['created'] as Map : {};
      if (mounted) {
        showToast(
          context,
          'Added ${created['days'] ?? 0} days, ${created['rooms'] ?? 0} rooms, ${created['slots'] ?? 0} slots',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyDefaults = false);
    }
  }

  Future<void> _quickAdd(String kind) async {
    if (_setupBusy.isNotEmpty) return;
    setState(() => _setupBusy = kind);
    try {
      if (kind == 'day') {
        final name = _dayNameCtrl.text.trim();
        if (name.isEmpty) {
          showToast(context, 'Enter day schedule name (e.g. MWF)', isError: true);
          return;
        }
        await ApiClient.instance.post(Endpoints.batchDays, {'name': name, 'seqNo': _days.length + 1});
        _dayNameCtrl.clear();
        if (mounted) showToast(context, 'Batch day added');
      } else if (kind == 'room') {
        final name = _roomNameCtrl.text.trim();
        if (name.isEmpty) {
          showToast(context, 'Enter class room name (e.g. Room 101)', isError: true);
          return;
        }
        await ApiClient.instance.post(Endpoints.classRooms, {'name': name, 'seqNo': _rooms.length + 1});
        _roomNameCtrl.clear();
        if (mounted) showToast(context, 'Class room added');
      } else if (kind == 'slot') {
        final start12 = _formatTime12h(_slotStart);
        final end12 = _formatTime12h(_slotEnd);
        final label = _slotLabelCtrl.text.trim().isNotEmpty ? _slotLabelCtrl.text.trim() : '$start12 - $end12';
        await ApiClient.instance.post(Endpoints.timeSchedules, {
          'label': label,
          'startTime': start12,
          'endTime': end12,
          'seqNo': _slots.length + 1,
        });
        _slotLabelCtrl.clear();
        if (mounted) showToast(context, 'Time slot added');
      }
      await _load();
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _setupBusy = '');
    }
  }

  Future<void> _toggleSetupStatus(String endpoint, Map<String, dynamic> row) async {
    try {
      final id = row['_id'] ?? row['id'];
      await ApiClient.instance.patch('$endpoint/$id/status', {});
      await _load();
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    }
  }

  Future<void> _editSetupRow(String kind, Map<String, dynamic> row) async {
    final isSlot = kind == 'slot';
    final nameCtrl = TextEditingController(
      text: (isSlot ? row['label'] : row['name'])?.toString() ?? '',
    );
    final startCtrl = TextEditingController(text: (row['startTime'] ?? '').toString());
    final endCtrl = TextEditingController(text: (row['endTime'] ?? '').toString());
    final seqCtrl = TextEditingController(text: '${row['seqNo'] ?? 1}');
    bool saving = false;

    final endpoint = kind == 'day'
        ? Endpoints.batchDays
        : kind == 'room'
            ? Endpoints.classRooms
            : Endpoints.timeSchedules;
    final title = kind == 'day'
        ? 'Edit Batch Day'
        : kind == 'room'
            ? 'Edit Class Room'
            : 'Edit Time Slot';

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: title,
          subtitle: isSlot ? (row['label'] ?? '').toString() : (row['name'] ?? '').toString(),
          icon: kind == 'day'
              ? Icons.date_range_outlined
              : kind == 'room'
                  ? Icons.meeting_room_outlined
                  : Icons.schedule_outlined,
          maxWidth: 420,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      setLocal(() => saving = true);
                      final payload = <String, dynamic>{
                        'seqNo': int.tryParse(seqCtrl.text) ?? 1,
                        if (isSlot) ...{
                          'label': nameCtrl.text.trim(),
                          'startTime': startCtrl.text.trim(),
                          'endTime': endCtrl.text.trim(),
                        } else
                          'name': nameCtrl.text.trim(),
                      };
                      try {
                        await ApiClient.instance.put('$endpoint/${row['_id'] ?? row['id']}', payload);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showToast(context, 'Updated successfully');
                        await _load();
                      } catch (e) {
                        if (mounted) showToast(context, e.toString(), isError: true);
                      } finally {
                        if (ctx.mounted) setLocal(() => saving = false);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: isSlot ? 'Display Label *' : 'Name *'),
              ),
              if (isSlot) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: TextField(controller: startCtrl, decoration: const InputDecoration(labelText: 'Start (e.g. 09:00 AM)'))),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: endCtrl, decoration: const InputDecoration(labelText: 'End (e.g. 11:00 AM)'))),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: seqCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Order (#)'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBatchEditor({
    Map<String, dynamic>? existing,
    String? prefillDayId,
    String? prefillSlotId,
    String? prefillRoomId,
  }) async {
    final activeDays = _days.where((d) => d['isActive'] != false).toList();
    final activeRooms = _rooms.where((r) => r['isActive'] != false).toList();
    final activeSlots = _slots.where((s) => s['isActive'] != false).toList();

    final nameCtrl = TextEditingController(text: (existing?['name'] ?? '').toString());
    String mode = (existing?['batchMode'] ?? 'Offline').toString();
    String status = (existing?['status'] ?? 'Running').toString();
    String dayId = (existing?['batchDays']?['_id'] ?? prefillDayId ?? (activeDays.isNotEmpty ? activeDays.first['_id'] : '')).toString();
    String slotId = (existing?['timeSchedule']?['_id'] ?? prefillSlotId ?? (activeSlots.isNotEmpty ? activeSlots.first['_id'] : '')).toString();
    String roomId = (existing?['classRoom']?['_id'] ?? prefillRoomId ?? (activeRooms.isNotEmpty ? activeRooms.first['_id'] : '')).toString();
    String facId = (existing?['faculty']?['_id'] ?? '').toString();
    String startDate = existing?['startDate'] != null && existing!['startDate'].toString().length >= 10
        ? existing['startDate'].toString().substring(0, 10)
        : '';
    String endDate = existing?['endDate'] != null && existing!['endDate'].toString().length >= 10
        ? existing['endDate'].toString().substring(0, 10)
        : '';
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
                        'startDate': startDate.isEmpty ? null : startDate,
                        'endDate': endDate.isEmpty ? null : endDate,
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
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: mode,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Batch Mode *'),
                      items: const [
                        DropdownMenuItem(value: 'Offline', child: Text('Offline')),
                        DropdownMenuItem(value: 'Online', child: Text('Online')),
                      ],
                      onChanged: (v) => setLocal(() => mode = v ?? 'Offline'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: const ['Running', 'Completed', 'Paused'].contains(status) ? status : 'Running',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const ['Running', 'Completed', 'Paused']
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (v) => setLocal(() => status = v ?? 'Running'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: activeDays.any((d) => d['_id'] == dayId) ? dayId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Batch Days *'),
                items: activeDays.map((d) => DropdownMenuItem(value: d['_id'].toString(), child: Text((d['name'] ?? '').toString(), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setLocal(() => dayId = v ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: activeSlots.any((s) => s['_id'] == slotId) ? slotId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Time Slot *'),
                items: activeSlots.map((s) => DropdownMenuItem(value: s['_id'].toString(), child: Text((s['label'] ?? '').toString(), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setLocal(() => slotId = v ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: activeRooms.any((r) => r['_id'] == roomId) ? roomId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Class Room *'),
                items: activeRooms.map((r) => DropdownMenuItem(value: r['_id'].toString(), child: Text((r['name'] ?? '').toString(), overflow: TextOverflow.ellipsis))).toList(),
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
                  Expanded(child: DateInputField(label: 'Start Date (Optional)', value: startDate, onChanged: (v) => setLocal(() => startDate = v))),
                  const SizedBox(width: 10),
                  Expanded(child: DateInputField(label: 'End Date (Optional)', value: endDate, onChanged: (v) => setLocal(() => endDate = v))),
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

  Widget _buildBatchesList(bool isFaculty) {
    final filtered = _batches.where((b) {
      if (_statusFilter == 'Running' && b['status'] != 'Running') return false;
      if (_statusFilter == 'Completed' && b['status'] != 'Completed') return false;
      if (_statusFilter == 'Offline' && (b['batchMode'] ?? 'Offline') != 'Offline') return false;
      if (_statusFilter == 'Online' && b['batchMode'] != 'Online') return false;
      return true;
    }).toList();

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in const ['ALL', 'Running', 'Completed', 'Offline', 'Online']) ...[
                ChoiceChip(
                  label: Text(f == 'ALL' ? 'All (${_batches.length})' : f),
                  selected: _statusFilter == f,
                  onSelected: (_) => setState(() => _statusFilter = f),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: filtered.isEmpty
              ? Align(
                  alignment: Alignment.topCenter,
                  child: EmptyState(
                    icon: Icons.calendar_today_outlined,
                    title: 'No batches found',
                    subtitle: isFaculty
                        ? 'No batches are currently assigned to you.'
                        : 'Create a batch or set up Days, Rooms & Slots first.',
                    action: !isFaculty
                        ? ElevatedButton.icon(
                            onPressed: () => _openBatchEditor(),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Create Batch'),
                          )
                        : null,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final b = filtered[i];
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
                                  onPressed: () => _openBatchEditor(existing: b),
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
    );
  }

  Widget _buildTimeTable(bool isFaculty) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final days = ((_timetable['days'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final rooms = ((_timetable['rooms'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final slots = ((_timetable['slots'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final runningBatches = ((_timetable['batches'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((b) => b['status'] == 'Running')
        .toList();

    final facultyMap = <String, String>{};
    for (final b in runningBatches) {
      final f = b['faculty'];
      if (f is Map && f['_id'] != null) {
        facultyMap[f['_id'].toString()] = (f['name'] ?? 'Faculty').toString();
      }
    }
    final facultyEntries = facultyMap.entries.toList()..sort((a, b) => a.value.compareTo(b.value));

    final visibleDays = _ttDayFilter.isEmpty
        ? days
        : days.where((d) => d['_id'].toString() == _ttDayFilter).toList();

    Map<String, dynamic>? findBatch(String slotId, String dayId, String roomId) {
      for (final b in runningBatches) {
        if (b['timeSchedule']?['_id']?.toString() == slotId &&
            b['batchDays']?['_id']?.toString() == dayId &&
            b['classRoom']?['_id']?.toString() == roomId &&
            (_ttFacultyFilter.isEmpty || b['faculty']?['_id']?.toString() == _ttFacultyFilter)) {
          return b;
        }
      }
      return null;
    }

    var occupied = 0;
    final totalCells = visibleDays.length * rooms.length * slots.length;
    for (final s in slots) {
      for (final d in visibleDays) {
        for (final r in rooms) {
          if (findBatch(s['_id'].toString(), d['_id'].toString(), r['_id'].toString()) != null) {
            occupied += 1;
          }
        }
      }
    }

    if (days.isEmpty || rooms.isEmpty || slots.isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: EmptyState(
          icon: Icons.table_chart_outlined,
          title: 'Timetable needs setup',
          subtitle: 'Set up Days, Class Rooms & Time Slots first to view your weekly timetable.',
          action: !isFaculty
              ? ElevatedButton.icon(
                  onPressed: () => _tabs.animateTo(2),
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text('Go to Days, Rooms & Slots'),
                )
              : null,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('All Days (${days.length})'),
                    selected: _ttDayFilter.isEmpty,
                    onSelected: (_) => setState(() => _ttDayFilter = ''),
                  ),
                  const SizedBox(width: 6),
                  for (final d in days) ...[
                    ChoiceChip(
                      label: Text((d['name'] ?? '').toString()),
                      selected: _ttDayFilter == d['_id'].toString(),
                      onSelected: (_) => setState(() => _ttDayFilter = d['_id'].toString()),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (facultyEntries.isNotEmpty)
                  SizedBox(
                    width: 185,
                    child: DropdownButtonFormField<String>(
                      initialValue: facultyEntries.any((e) => e.key == _ttFacultyFilter) ? _ttFacultyFilter : '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Faculty Filter'),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('All Faculty')),
                        ...facultyEntries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (v) => setState(() => _ttFacultyFilter = v ?? ''),
                    ),
                  ),
                StatusBadge(label: '$occupied Occupied', variant: BadgeVariant.info),
                StatusBadge(label: '${(totalCells - occupied).clamp(0, totalCells)} Free Slots', variant: BadgeVariant.success),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: AppCard(
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: WidgetStatePropertyAll(
                    isDark ? AppColors.darkThBg : AppColors.lightThBg,
                  ),
                  dataRowMinHeight: 78,
                  dataRowMaxHeight: 118,
                  horizontalMargin: 12,
                  columnSpacing: 10,
                  border: TableBorder.all(
                    color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    width: 0.7,
                  ),
                  columns: [
                    const DataColumn(
                      label: Text('Time Slot', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                    for (final d in visibleDays)
                      for (final r in rooms)
                        DataColumn(
                          label: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text((d['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                              Text((r['name'] ?? '').toString(), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: Theme.of(context).hintColor)),
                            ],
                          ),
                        ),
                  ],
                  rows: [
                    for (final slot in slots)
                      DataRow(
                        cells: [
                          DataCell(
                            SizedBox(
                              width: 118,
                              child: Text(
                                (slot['label'] ?? '').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                          for (final d in visibleDays)
                            for (final r in rooms)
                              DataCell(
                                SizedBox(
                                  width: 182,
                                  child: Builder(
                                    builder: (_) {
                                      final batch = findBatch(
                                        slot['_id'].toString(),
                                        d['_id'].toString(),
                                        r['_id'].toString(),
                                      );
                                      if (batch == null) {
                                        if (isFaculty) {
                                          return Center(
                                            child: Text(
                                              'Free',
                                              style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                                            ),
                                          );
                                        }
                                        return Center(
                                          child: OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              minimumSize: Size.zero,
                                              side: BorderSide(
                                                color: (isDark ? AppColors.darkPrimary : AppColors.lightPrimary).withValues(alpha: 0.35),
                                              ),
                                            ),
                                            onPressed: () => _openBatchEditor(
                                              prefillDayId: d['_id'].toString(),
                                              prefillSlotId: slot['_id'].toString(),
                                              prefillRoomId: r['_id'].toString(),
                                            ),
                                            child: const Text('+ Free Slot', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                          ),
                                        );
                                      }
                                      final accent = _resolveSlotColor(batch['faculty']);
                                      final count = ((batch['students'] as List?) ?? []).length;
                                      final courses = ((batch['courses'] as List?) ?? [])
                                          .map((c) => c is Map ? (c['name'] ?? '') : '')
                                          .where((e) => e.toString().isNotEmpty)
                                          .take(2)
                                          .join(', ');
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: isFaculty ? null : () => _openBatchEditor(existing: batch),
                                        child: Container(
                                          margin: const EdgeInsets.symmetric(vertical: 4),
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border(
                                              left: BorderSide(color: accent, width: 3.2),
                                              top: BorderSide(color: accent.withValues(alpha: 0.25)),
                                              right: BorderSide(color: accent.withValues(alpha: 0.25)),
                                              bottom: BorderSide(color: accent.withValues(alpha: 0.25)),
                                            ),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      (batch['name'] ?? '').toString(),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 12,
                                                        color: isDark ? AppColors.darkText : AppColors.lightText,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: accent.withValues(alpha: 0.2),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      (batch['batchMode'] ?? 'Offline').toString(),
                                                      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: accent),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${batch['faculty']?['name'] ?? 'Faculty'} · $count stu',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, fontWeight: FontWeight.w600),
                                              ),
                                              if (courses.isNotEmpty)
                                                Text(
                                                  courses,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 10.5, color: accent, fontWeight: FontWeight.w700),
                                                ),
                                              if (batch['endDate'] != null)
                                                Text(
                                                  'Ends ${fmtDate(batch['endDate'])}',
                                                  style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor),
                                                ),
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
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSetupTab(bool isFaculty) {
    final showQuickDefaults = _days.isEmpty || _rooms.isEmpty || _slots.isEmpty;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        children: [
          if (!isFaculty && showQuickDefaults) ...[
            FadeSlideEntrance(
              index: 0,
              child: AppCard(
                borderColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Quick Start Setup', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        SizedBox(height: 2),
                        Text(
                          'Add standard Days (MWF, TTS, Daily), Rooms (Room 101, Lab 1) & Time Slots in 1 click.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: _busyDefaults ? null : _setupDefaults,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(_busyDefaults ? 'Adding...' : 'Add Standard Defaults'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Class Rooms
          FadeSlideEntrance(
            index: 1,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Class Rooms (${_rooms.length})', style: const TextStyle(fontFamily: AppTheme.displayFont, fontSize: 16, fontWeight: FontWeight.w700)),
                  if (!isFaculty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _roomNameCtrl,
                            decoration: const InputDecoration(hintText: 'e.g. Room 101 or Lab 1'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _setupBusy == 'room' ? null : () => _quickAdd('room'),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (_rooms.isEmpty)
                    const EmptyState(icon: Icons.meeting_room_outlined, title: 'No class rooms added yet')
                  else
                    for (int i = 0; i < _rooms.length; i++) ...[
                      _SetupRow(
                        indexLabel: '${_rooms[i]['seqNo'] ?? i + 1}',
                        title: (_rooms[i]['name'] ?? '').toString(),
                        active: _rooms[i]['isActive'] != false,
                        canEdit: !isFaculty,
                        onEdit: () => _editSetupRow('room', _rooms[i]),
                        onToggle: () => _toggleSetupStatus(Endpoints.classRooms, _rooms[i]),
                      ),
                      if (i < _rooms.length - 1) const Divider(height: 1),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Batch Days
          FadeSlideEntrance(
            index: 2,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Batch Days (${_days.length})', style: const TextStyle(fontFamily: AppTheme.displayFont, fontSize: 16, fontWeight: FontWeight.w700)),
                  if (!isFaculty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _dayNameCtrl,
                            decoration: const InputDecoration(hintText: 'e.g. MWF (Mon-Wed-Fri)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _setupBusy == 'day' ? null : () => _quickAdd('day'),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (_days.isEmpty)
                    const EmptyState(icon: Icons.date_range_outlined, title: 'No batch days added yet')
                  else
                    for (int i = 0; i < _days.length; i++) ...[
                      _SetupRow(
                        indexLabel: '${_days[i]['seqNo'] ?? i + 1}',
                        title: (_days[i]['name'] ?? '').toString(),
                        active: _days[i]['isActive'] != false,
                        canEdit: !isFaculty,
                        onEdit: () => _editSetupRow('day', _days[i]),
                        onToggle: () => _toggleSetupStatus(Endpoints.batchDays, _days[i]),
                      ),
                      if (i < _days.length - 1) const Divider(height: 1),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Time Schedules / Slots
          FadeSlideEntrance(
            index: 3,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Time Schedules / Slots (${_slots.length})', style: const TextStyle(fontFamily: AppTheme.displayFont, fontSize: 16, fontWeight: FontWeight.w700)),
                  if (!isFaculty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showTimePicker(context: context, initialTime: _slotStart);
                              if (picked != null) setState(() => _slotStart = picked);
                            },
                            icon: const Icon(Icons.schedule_outlined, size: 16),
                            label: Text('Start: ${_formatTime12h(_slotStart)}'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showTimePicker(context: context, initialTime: _slotEnd);
                              if (picked != null) setState(() => _slotEnd = picked);
                            },
                            icon: const Icon(Icons.schedule_outlined, size: 16),
                            label: Text('End: ${_formatTime12h(_slotEnd)}'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _slotLabelCtrl,
                            decoration: InputDecoration(
                              hintText: 'Label (auto: ${_formatTime12h(_slotStart)} - ${_formatTime12h(_slotEnd)})',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _setupBusy == 'slot' ? null : () => _quickAdd('slot'),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add Slot'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (_slots.isEmpty)
                    const EmptyState(icon: Icons.schedule_outlined, title: 'No time slots added yet')
                  else
                    for (int i = 0; i < _slots.length; i++) ...[
                      _SetupRow(
                        indexLabel: '${_slots[i]['seqNo'] ?? i + 1}',
                        title: (_slots[i]['label'] ?? '').toString(),
                        subtitle: '${_slots[i]['startTime'] ?? ''} – ${_slots[i]['endTime'] ?? ''}',
                        active: _slots[i]['isActive'] != false,
                        canEdit: !isFaculty,
                        onEdit: () => _editSetupRow('slot', _slots[i]),
                        onToggle: () => _toggleSetupStatus(Endpoints.timeSchedules, _slots[i]),
                      ),
                      if (i < _slots.length - 1) const Divider(height: 1),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFaculty = context.watch<AuthProvider>().user?.isFaculty ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        children: [
          ResponsiveSearchActionBar(
            leading: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: isFaculty ? 'My Batches (${_batches.length})' : 'Batches (${_batches.length})'),
                const Tab(text: 'My Time Table'),
                const Tab(text: 'Days, Rooms & Slots'),
              ],
            ),
            actions: [
              if (!isFaculty)
                ElevatedButton.icon(
                  onPressed: () => _openBatchEditor(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Create Batch'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading batches & timetable...')
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _buildBatchesList(isFaculty),
                      _buildTimeTable(isFaculty),
                      _buildSetupTab(isFaculty),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _SetupRow extends StatelessWidget {
  final String indexLabel;
  final String title;
  final String? subtitle;
  final bool active;
  final bool canEdit;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  const _SetupRow({
    required this.indexLabel,
    required this.title,
    this.subtitle,
    required this.active,
    required this.canEdit,
    required this.onEdit,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Text(
              indexLabel,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                if (subtitle != null && subtitle!.trim().isNotEmpty)
                  Text(subtitle!, style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
              ],
            ),
          ),
          StatusBadge(label: active ? 'Active' : 'Off', variant: active ? BadgeVariant.success : BadgeVariant.warning),
          if (canEdit) ...[
            const SizedBox(width: 6),
            IconButton(tooltip: 'Edit', onPressed: onEdit, icon: const Icon(Icons.edit_outlined, size: 18)),
            IconButton(
              tooltip: active ? 'Disable' : 'Enable',
              onPressed: onToggle,
              icon: Icon(active ? Icons.toggle_on_rounded : Icons.toggle_off_outlined, size: 24, color: active ? AppColors.success : null),
            ),
          ],
        ],
      ),
    );
  }
}
