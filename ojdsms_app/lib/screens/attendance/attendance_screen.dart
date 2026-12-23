import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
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
      final list = ((res is Map ? res['data'] : res) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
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
      showToast(context, 'Attendance saved for ${fmtDate(_date)}');
    } catch (e) {
      showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 240,
                child: DropdownButtonFormField<String>(
                  value: _selectedBatch != null ? (_selectedBatch!['_id'] ?? _selectedBatch!['id']).toString() : null,
                  decoration: const InputDecoration(labelText: 'Select Batch'),
                  items: _batches
                      .map((b) => DropdownMenuItem(value: (b['_id'] ?? b['id']).toString(), child: Text((b['name'] ?? '').toString())))
                      .toList(),
                  onChanged: (id) {
                    final b = _batches.firstWhere((x) => (x['_id'] ?? x['id']).toString() == id);
                    _selectBatch(b);
                  },
                ),
              ),
              SizedBox(
                width: 170,
                child: DateInputField(
                  label: 'Date',
                  value: _date,
                  onChanged: (v) {
                    setState(() => _date = v);
                    if (_selectedBatch != null) _selectBatch(_selectedBatch!);
                  },
                ),
              ),
              ElevatedButton.icon(
                onPressed: _saving || _entries.isEmpty ? null : _save,
                icon: const Icon(Icons.check, size: 16),
                label: Text(_saving ? 'Saving...' : 'Save Attendance'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading()
                : _entries.isEmpty
                    ? const EmptyState(icon: Icons.fact_check_outlined, title: 'No students in selected batch')
                    : ListView.separated(
                        itemCount: _entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final e = _entries[i];
                          return AppCard(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(e['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
                                      Text(e['code'].toString(), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                                    ],
                                  ),
                                ),
                                DropdownButton<String>(
                                  value: e['status'].toString(),
                                  items: const ['Present', 'Absent', 'Lab', 'Leave', 'Holiday', 'NotClass']
                                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                      .toList(),
                                  onChanged: (v) => setState(() => e['status'] = v ?? 'Present'),
                                ),
                              ],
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

