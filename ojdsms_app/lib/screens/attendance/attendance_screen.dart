import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/date_input_field.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<Map<String, dynamic>> _batches = [];
  Map<String, dynamic>? _selectedBatch;
  List<Map<String, dynamic>> _entries = [];
  String _date = toInputDate();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadBatches();
  }

  Future<void> _loadBatches() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.instance.get('${Endpoints.attendance}/batches');
      final list = parseApiList(res);
      if (!mounted) return;
      setState(() => _batches = list);
      if (list.isNotEmpty) _selectBatch(list.first);
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectBatch(Map<String, dynamic> batch) async {
    setState(() {
      _selectedBatch = batch;
      _loading = true;
    });
    try {
      final res = await ApiClient.instance.get(
        '${Endpoints.attendance}/batch/${batch['_id'] ?? batch['id']}',
        query: {'date': _date},
      );
      if (!mounted) return;
      final students = ((res is Map ? (res['students'] ?? res['entries']) : []) as List? ?? []);
      setState(() {
        _entries = students.map((s) {
          final m = Map<String, dynamic>.from(s as Map);
          return {
            'studentId': (m['studentId'] ?? m['student']?['_id'] ?? m['_id']).toString(),
            'name': (m['student']?['name'] ?? m['name'] ?? 'Student').toString(),
            'code': (m['student']?['studentCode'] ?? m['studentCode'] ?? '').toString(),
            'status': (m['status'] ?? 'Present').toString(),
          };
        }).toList();
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_selectedBatch == null || _entries.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ApiClient.instance.post('${Endpoints.attendance}/mark', {
        'batchId': _selectedBatch!['_id'] ?? _selectedBatch!['id'],
        'date': _date,
        'entries': _entries.map((e) => {'student': e['studentId'], 'status': e['status']}).toList(),
      });
      if (mounted) showToast(context, 'Attendance saved for ${fmtDate(_date)}');
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 640;
              final batchField = DropdownButtonFormField<String>(
                initialValue: _selectedBatch != null ? (_selectedBatch!['_id'] ?? _selectedBatch!['id']).toString() : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Select Batch'),
                items: _batches
                    .map((b) => DropdownMenuItem(value: (b['_id'] ?? b['id']).toString(), child: Text((b['name'] ?? '').toString(), overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (id) {
                  if (id == null) return;
                  final b = _batches.firstWhere((x) => (x['_id'] ?? x['id']).toString() == id);
                  _selectBatch(b);
                },
              );
              final dateField = DateInputField(
                label: 'Date',
                value: _date,
                onChanged: (v) {
                  setState(() => _date = v);
                  if (_selectedBatch != null) _selectBatch(_selectedBatch!);
                },
              );
              final saveBtn = ElevatedButton.icon(
                onPressed: _saving || _entries.isEmpty ? null : _save,
                icon: const Icon(Icons.check_rounded, size: 17),
                label: Text(_saving ? 'Saving...' : 'Save Attendance'),
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    batchField,
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(child: dateField),
                        const SizedBox(width: 8),
                        SizedBox(height: 44, child: saveBtn),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(width: 260, child: batchField),
                  const SizedBox(width: 10),
                  SizedBox(width: 180, child: dateField),
                  const Spacer(),
                  SizedBox(height: 44, child: saveBtn),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading attendance...')
                : _entries.isEmpty
                    ? const Align(
                        alignment: Alignment.topCenter,
                        child: EmptyState(
                          icon: Icons.fact_check_outlined,
                          title: 'No students in selected batch',
                          subtitle: 'Assign students to a batch to mark daily attendance.',
                        ),
                      )
                    : ListView.separated(
                        itemCount: _entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final e = _entries[i];
                          return FadeSlideEntrance(
                            index: i,
                            child: AppCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(e['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                        Text(e['code'].toString(), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                                      ],
                                    ),
                                  ),
                                  DropdownButton<String>(
                                    value: e['status'].toString(),
                                    underline: const SizedBox.shrink(),
                                    items: const ['Present', 'Absent', 'Lab', 'Leave', 'Holiday', 'NotClass']
                                        .map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))))
                                        .toList(),
                                    onChanged: (v) => setState(() => e['status'] = v ?? 'Present'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
