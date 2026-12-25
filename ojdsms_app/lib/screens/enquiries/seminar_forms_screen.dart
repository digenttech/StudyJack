import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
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
      final res = await ApiClient.instance.get(Endpoints.seminarForms, forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _forms = parseApiList(res);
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
    bool saving = false;
    String? dialogError;

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: existing == null ? 'Create Seminar Form' : 'Edit Seminar Form',
          subtitle: 'Public QR registration form for seminar leads',
          icon: Icons.qr_code_2_rounded,
          maxWidth: 460,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (titleCtrl.text.trim().isEmpty) {
                        setLocal(() => dialogError = 'Please enter a seminar form title.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        dialogError = null;
                      });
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
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showToast(context, 'Seminar form saved');
                          await _load();
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setLocal(() => dialogError = e.toString());
                        } else if (mounted) {
                          showToast(context, e.toString(), isError: true);
                        }
                      } finally {
                        if (ctx.mounted) setLocal(() => saving = false);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dialogError != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 17, color: AppColors.danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          dialogError!,
                          style: const TextStyle(color: AppColors.danger, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title *')),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description', alignLabelWithHint: true),
              ),
              const SizedBox(height: 12),
              TextField(controller: venueCtrl, decoration: const InputDecoration(labelText: 'Venue')),
              const SizedBox(height: 12),
              TextField(controller: speakerCtrl, decoration: const InputDecoration(labelText: 'Speaker')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(controller: dateCtrl, decoration: const InputDecoration(labelText: 'Date (e.g. 25 Dec)')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(controller: timeCtrl, decoration: const InputDecoration(labelText: 'Time (e.g. 11 AM)')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _viewResponses(Map<String, dynamic> form) async {
    final id = form['_id'] ?? form['id'];
    List<Map<String, dynamic>> rows = [];
    try {
      final res = await ApiClient.instance.get('${Endpoints.seminarForms}/$id/responses');
      rows = parseApiList(res);
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
      return;
    }
    if (!mounted) return;
    showAppDialog<void>(
      context: context,
      builder: (ctx) => AppFormDialog(
        title: (form['title'] ?? 'Responses').toString(),
        subtitle: '${rows.length} submission${rows.length == 1 ? '' : 's'}',
        icon: Icons.inbox_outlined,
        maxWidth: 480,
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          if (rows.any((r) => r['convertedToEnquiry'] != true))
            ElevatedButton(
              onPressed: () async {
                await ApiClient.instance.post('${Endpoints.seminarForms}/$id/convert-all');
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  showToast(context, 'All responses converted to enquiries');
                  _load();
                }
              },
              child: const Text('Convert All'),
            ),
        ],
        child: rows.isEmpty
            ? const EmptyState(icon: Icons.inbox_outlined, title: 'No submissions yet')
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < rows.length; i++) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((rows[i]['name'] ?? '—').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${rows[i]['phone'] ?? '—'} · ${rows[i]['courseInterest'] ?? '—'} · ${fmtDate(rows[i]['submittedAt'] ?? rows[i]['createdAt'])}'),
                      trailing: rows[i]['convertedToEnquiry'] == true
                          ? const StatusBadge(label: 'Converted', variant: BadgeVariant.success)
                          : const StatusBadge(label: 'New', variant: BadgeVariant.info),
                    ),
                    if (i < rows.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Seminar Forms (${_forms.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('New Form'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading seminar forms...')
                : _forms.isEmpty
                    ? const Align(
                        alignment: Alignment.topCenter,
                        child: EmptyState(
                          icon: Icons.qr_code_2_rounded,
                          title: 'No seminar forms created',
                          subtitle: 'Create a form to generate a shareable registration link.',
                        ),
                      )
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
                            return FadeSlideEntrance(
                              index: i,
                              child: AppCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            (f['title'] ?? '').toString(),
                                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StatusBadge(
                                          label: active ? 'Active' : 'Paused',
                                          variant: active ? BadgeVariant.success : BadgeVariant.warning,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      'Slug: /s/$slug · Responses: ${f['responseCount'] ?? f['_count']?['responses'] ?? 0} · ${f['venue'] ?? '—'}',
                                      style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        OutlinedButton.icon(
                                          icon: const Icon(Icons.copy_rounded, size: 14),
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
