import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/common_widgets.dart';

class SeminarFormsScreen extends StatefulWidget {
  const SeminarFormsScreen({super.key});

  @override
  State<SeminarFormsScreen> createState() => _SeminarFormsScreenState();
}

class _SeminarFormsScreenState extends State<SeminarFormsScreen> {
  List<Map<String, dynamic>> _forms = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.instance.get(Endpoints.seminarForms);
      if (!mounted) return;
      setState(() {
        _forms = ((res is Map ? res['data'] : res) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([Map<String, dynamic>? existing]) async {
    final titleCtrl = TextEditingController(text: (existing?['title'] ?? '').toString());
    final venueCtrl = TextEditingController(text: (existing?['venue'] ?? '').toString());
    final speakerCtrl = TextEditingController(text: (existing?['speaker'] ?? '').toString());
    final dateCtrl = TextEditingController(text: (existing?['seminarDate'] ?? '').toString());
    final timeCtrl = TextEditingController(text: (existing?['seminarTime'] ?? '').toString());
    final descCtrl = TextEditingController(text: (existing?['description'] ?? '').toString());

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Create Seminar Form' : 'Edit Seminar Form'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title *')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
                const SizedBox(height: 10),
                TextField(controller: venueCtrl, decoration: const InputDecoration(labelText: 'Venue')),
                const SizedBox(height: 10),
                TextField(controller: speakerCtrl, decoration: const InputDecoration(labelText: 'Speaker')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: dateCtrl, decoration: const InputDecoration(labelText: 'Date (e.g. 25 Dec)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: timeCtrl, decoration: const InputDecoration(labelText: 'Time (e.g. 11 AM)'))),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              final payload = {
                'title': titleCtrl.text.trim(),
                'description': descCtrl.text.trim(),
                'venue': venueCtrl.text.trim(),
                'speaker': speakerCtrl.text.trim(),
                'seminarDate': dateCtrl.text.trim(),
                'seminarTime': timeCtrl.text.trim(),
              };
              try {
                if (existing == null) {
                  await ApiClient.instance.post(Endpoints.seminarForms, payload);
                } else {
                  await ApiClient.instance.put('${Endpoints.seminarForms}/${existing['_id'] ?? existing['id']}', payload);
                }
                Navigator.pop(ctx);
                showToast(context, 'Seminar form saved');
                _load();
              } catch (e) {
                showToast(context, e.toString(), isError: true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _viewResponses(Map<String, dynamic> form) async {
    final id = form['_id'] ?? form['id'];
    List<Map<String, dynamic>> rows = [];
    try {
      final res = await ApiClient.instance.get('${Endpoints.seminarForms}/$id/responses');
      rows = ((res is Map ? res['data'] : res) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      showToast(context, e.toString(), isError: true);
      return;
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Expanded(child: Text('${form['title']} (${rows.length})')),
            if (rows.any((r) => r['convertedToEnquiry'] != true))
              ElevatedButton(
                onPressed: () async {
                  await ApiClient.instance.post('${Endpoints.seminarForms}/$id/convert-all');
                  Navigator.pop(ctx);
                  showToast(context, 'All responses converted to enquiries');
                  _load();
                },
                child: const Text('Convert All'),
              ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: rows.isEmpty
              ? const EmptyState(icon: Icons.inbox_outlined, title: 'No submissions yet')
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      return ListTile(
                        title: Text((r['name'] ?? '—').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${r['phone'] ?? '—'} · ${r['courseInterest'] ?? '—'} · ${fmtDate(r['submittedAt'] ?? r['createdAt'])}'),
                        trailing: r['convertedToEnquiry'] == true
                            ? const StatusBadge(label: 'Converted', variant: BadgeVariant.success)
                            : const StatusBadge(label: 'New', variant: BadgeVariant.info),
                      );
                    },
                  ),
                ),
        ),
        actions: [OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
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
              Text('Seminar Forms (${_forms.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ElevatedButton.icon(onPressed: () => _openEditor(), icon: const Icon(Icons.add, size: 16), label: const Text('New Form')),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading()
                : _forms.isEmpty
                    ? const EmptyState(icon: Icons.qr_code_2_rounded, title: 'No seminar forms created')
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: _forms.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final f = _forms[i];
                            final id = f['_id'] ?? f['id'];
                            final slug = (f['slug'] ?? '').toString();
                            final active = f['isActive'] != false;
                            return AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text((f['title'] ?? '').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                                      StatusBadge(label: active ? 'Active' : 'Paused', variant: active ? BadgeVariant.success : BadgeVariant.warning),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text('Slug: /s/$slug · Responses: ${f['responseCount'] ?? f['_count']?['responses'] ?? 0} · ${f['venue'] ?? '—'}', style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.copy, size: 14),
                                        label: const Text('Copy Link'),
                                        onPressed: () {
                                          Clipboard.setData(ClipboardData(text: 'https://student-management-system-mern-1.onrender.com/s/$slug'));
                                          showToast(context, 'Seminar link copied');
                                        },
                                      ),
                                      OutlinedButton(onPressed: () => _viewResponses(f), child: const Text('Responses')),
                                      OutlinedButton(onPressed: () => _openEditor(f), child: const Text('Edit')),
                                      OutlinedButton(
                                        onPressed: () async {
                                          await ApiClient.instance.patch('${Endpoints.seminarForms}/$id/status', {'isActive': !active});
                                          _load();
                                        },
                                        child: Text(active ? 'Pause' : 'Activate'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () async {
                                          if (await confirmDialog(context, title: 'Delete Form', message: 'Delete "${f['title']}"?', danger: true)) {
                                            await ApiClient.instance.delete('${Endpoints.seminarForms}/$id');
                                            _load();
                                          }
                                        },
                                        child: const Text('Delete'),
                                      ),
                                    ],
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

