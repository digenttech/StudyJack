import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/date_input_field.dart';

class EnquiriesScreen extends StatefulWidget {
  final ValueChanged<Map<String, dynamic>> onRegisterStudent;
  const EnquiriesScreen({super.key, required this.onRegisterStudent});

  @override
  State<EnquiriesScreen> createState() => _EnquiriesScreenState();
}

class _EnquiriesScreenState extends State<EnquiriesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  List<Map<String, dynamic>> _walkins = [];
  List<Map<String, dynamic>> _online = [];
  List<Map<String, dynamic>> _seminarLeads = [];
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;
  String _search = '';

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
        ApiClient.instance.get(Endpoints.enquiries, query: {'search': _search, 'limit': 50}),
        ApiClient.instance.get(Endpoints.onlineEnquiries, query: {'search': _search, 'limit': 50}),
        ApiClient.instance.get('${Endpoints.seminarForms}/responses', query: {'search': _search, 'limit': 50}),
        ApiClient.instance.get(Endpoints.lookups, cacheTtl: const Duration(seconds: 60)),
      ]);
      if (!mounted) return;
      final w = results[0];
      final o = results[1];
      final sem = results[2];
      final lk = results[3];
      setState(() {
        _walkins = ((w is Map ? w['data'] : w) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _online = ((o is Map ? o['data'] : o) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _seminarLeads = ((sem is Map ? sem['data'] : sem) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _courses = ((lk is Map ? lk['courses'] : []) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showFollowUpHistory(Map<String, dynamic> row) async {
    Map<String, dynamic> current = row;
    try {
      final fresh = await ApiClient.instance.get('${Endpoints.enquiries}/${row['_id'] ?? row['id']}');
      if (fresh is Map) current = Map<String, dynamic>.from(fresh);
    } catch (_) {}
    if (!mounted) return;
    final list = ((current['followUps'] as List?) ?? []).cast<Map>();

    showAppDialog<void>(
      context: context,
      builder: (ctx) => AppFormDialog(
        title: (current['name'] ?? 'Enquiry').toString(),
        subtitle: 'Follow-up History (${list.length})${(current['enquiryNo'] ?? '').toString().isNotEmpty ? ' • ${current['enquiryNo']}' : ''}',
        icon: Icons.history_rounded,
        maxWidth: 460,
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _openAddFollowUp(current);
            },
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Follow-Up'),
          ),
        ],
        child: list.isEmpty
            ? const EmptyState(icon: Icons.history_rounded, title: 'No follow-ups recorded yet')
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < list.length; i++) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).brightness == Brightness.dark ? AppColors.darkRaised : AppColors.lightRaised,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: i == 0 ? Colors.amber.withValues(alpha: 0.55) : Theme.of(ctx).dividerColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      fmtDate(list[i]['dueDate'] ?? list[i]['createdAt']),
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                                    ),
                                    if (i == 0) const StatusBadge(label: 'LATEST', variant: BadgeVariant.warning),
                                  ],
                                ),
                              ),
                              StatusBadge(
                                label: list[i]['isDead'] == true ? 'Dead' : 'Logged',
                                variant: list[i]['isDead'] == true ? BadgeVariant.danger : BadgeVariant.success,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text((list[i]['remark'] ?? '').toString(), style: const TextStyle(fontSize: 13.5)),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('By: ${list[i]['createdByName'] ?? 'Staff'}', style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).hintColor)),
                              Text(fmtDate(list[i]['createdAt']), style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).hintColor)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (i < list.length - 1) const SizedBox(height: 8),
                  ],
                ],
              ),
      ),
    );
  }

  Future<void> _openAddFollowUp(Map<String, dynamic> row) async {
    final remarkCtrl = TextEditingController();
    String dueDate = toInputDate();
    bool isDead = row['isDead'] == true;
    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: 'Add Follow-Up',
          subtitle: (row['name'] ?? '').toString(),
          icon: Icons.event_note_outlined,
          maxWidth: 420,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (remarkCtrl.text.trim().isEmpty) {
                  showToast(context, 'Enter a follow-up remark', isError: true);
                  return;
                }
                try {
                  await ApiClient.instance.post('${Endpoints.enquiries}/${row['_id'] ?? row['id']}/follow-ups', {
                    'remark': remarkCtrl.text.trim(),
                    'dueDate': dueDate,
                    'isDead': isDead,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    showToast(context, 'Follow-up saved');
                    _load();
                  }
                } catch (e) {
                  if (mounted) showToast(context, e.toString(), isError: true);
                }
              },
              child: const Text('Save Follow-Up'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DateInputField(
                label: 'Next Due Date',
                value: dueDate,
                onChanged: (v) => setLocal(() => dueDate = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: remarkCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Remark *', alignLabelWithHint: true),
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mark Lead Dead', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                value: isDead,
                onChanged: (v) => setLocal(() => isDead = v ?? false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openNewEnquiry([Map<String, dynamic>? existing]) async {
    final nameCtrl = TextEditingController(text: (existing?['name'] ?? '').toString());
    final mobileCtrl = TextEditingController(text: (existing?['mobile'] ?? '').toString());
    final fatherCtrl = TextEditingController(text: (existing?['fatherName'] ?? '').toString());
    final emailCtrl = TextEditingController(text: (existing?['email'] ?? '').toString());
    final addrCtrl = TextEditingController(text: (existing?['address'] ?? '').toString());
    final refCtrl = TextEditingController(text: (existing?['referenceBy'] ?? '').toString());
    String enqDate = (existing?['enquiryDate'] ?? '').toString().isNotEmpty
        ? existing!['enquiryDate'].toString().substring(0, 10)
        : toInputDate();
    String batchMode = (existing?['batchMode'] ?? 'Offline').toString();
    final selectedCourses = ((existing?['courses'] as List?) ?? [])
        .map((c) => c is Map ? (c['_id'] ?? c['id']).toString() : c.toString())
        .toList();
    bool saving = false;

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: existing == null ? 'New Enquiry' : 'Edit Enquiry',
          subtitle: existing == null ? 'Capture a new walk-in lead' : (existing['enquiryNo'] ?? '').toString(),
          icon: Icons.person_search_outlined,
          maxWidth: 480,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      final payload = {
                        'enquiryDate': enqDate,
                        'name': nameCtrl.text.trim(),
                        'mobile': mobileCtrl.text.trim(),
                        'fatherName': fatherCtrl.text.trim(),
                        'address': addrCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        'referenceBy': refCtrl.text.trim(),
                        'batchMode': batchMode,
                        'courses': selectedCourses,
                      };
                      try {
                        if (existing == null) {
                          await ApiClient.instance.post(Endpoints.enquiries, payload);
                        } else {
                          await ApiClient.instance.put('${Endpoints.enquiries}/${existing['_id'] ?? existing['id']}', payload);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showToast(context, existing == null ? 'Enquiry created' : 'Enquiry updated');
                          _load();
                        }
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DateInputField(
                label: 'Enquiry Date',
                required: true,
                value: enqDate,
                onChanged: (v) => setLocal(() => enqDate = v),
              ),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Applicant Name *')),
              const SizedBox(height: 12),
              TextField(controller: mobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile *')),
              const SizedBox(height: 12),
              TextField(controller: fatherCtrl, decoration: const InputDecoration(labelText: 'Father Name *')),
              const SizedBox(height: 12),
              TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Address *')),
              const SizedBox(height: 12),
              TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: 12),
              TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Reference By')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: batchMode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Batch Mode'),
                items: const [
                  DropdownMenuItem(value: 'Offline', child: Text('Offline')),
                  DropdownMenuItem(value: 'Online', child: Text('Online')),
                ],
                onChanged: (v) => setLocal(() => batchMode = v ?? 'Offline'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedCourses.isNotEmpty && _courses.any((c) => c['_id'] == selectedCourses.first)
                    ? selectedCourses.first
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Interested Course'),
                items: _courses
                    .map(
                      (c) => DropdownMenuItem(
                        value: c['_id'].toString(),
                        child: Text((c['name'] ?? '').toString(), overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setLocal(() {
                    selectedCourses
                      ..clear()
                      ..add(v);
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                Tab(text: 'Walk-in (${_walkins.length})'),
                Tab(text: 'Online (${_online.length})'),
                Tab(text: 'Seminar (${_seminarLeads.length})'),
              ],
            ),
            searchHint: 'Search name / mobile...',
            onSearchChanged: (v) {
              _search = v;
              _load();
            },
            actions: [
              ElevatedButton.icon(
                onPressed: () => _openNewEnquiry(),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('New Enquiry'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading enquiries...')
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _buildWalkinList(),
                      _buildOnlineList(),
                      _buildSeminarLeadsList(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildWalkinList() {
    if (_walkins.isEmpty) {
      return const EmptyState(
        icon: Icons.person_search_outlined,
        title: 'No walk-in enquiries found',
        subtitle: 'Create a new enquiry to start tracking follow-ups.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: _walkins.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final r = _walkins[i];
          final followUps = (r['followUps'] as List?) ?? [];
          final latest = followUps.isNotEmpty ? followUps.first : null;
          final extraCount = followUps.length > 1 ? followUps.length - 1 : 0;
          final courseNames = ((r['courses'] as List?) ?? [])
              .map((c) => c is Map ? c['name'] : c)
              .where((e) => e != null)
              .join(', ');
          return FadeSlideEntrance(
            index: i,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text((r['name'] ?? '').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            if ((r['enquiryNo'] ?? '').toString().isNotEmpty)
                              StatusBadge(label: (r['enquiryNo']).toString(), variant: BadgeVariant.info),
                            StatusBadge(
                              label: (r['batchMode'] ?? 'Offline').toString(),
                              variant: r['batchMode'] == 'Online' ? BadgeVariant.info : BadgeVariant.success,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(fmtDate(r['enquiryDate']), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Mobile: ${r['mobile'] ?? '—'} · Course: ${courseNames.isEmpty ? '—' : courseNames} · Due: ${fmtDate(r['dueDate'])}',
                    style: const TextStyle(fontSize: 12.5, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _showFollowUpHistory(r),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Icon(Icons.history_rounded, size: 15),
                          Text(
                            latest is Map ? (latest['remark'] ?? 'Enquiry Created').toString() : 'Enquiry Created',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          if (extraCount > 0) StatusBadge(label: '+$extraCount', variant: BadgeVariant.warning),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton(onPressed: () => _openAddFollowUp(r), child: const Text('Follow')),
                      OutlinedButton(onPressed: () => _openNewEnquiry(r), child: const Text('Edit')),
                      OutlinedButton(
                        onPressed: () async {
                          try {
                            await ApiClient.instance.patch('${Endpoints.enquiries}/${r['_id'] ?? r['id']}/dead', {'isDead': !(r['isDead'] == true)});
                            if (mounted) {
                              showToast(context, r['isDead'] == true ? 'Lead reopened' : 'Lead marked dead');
                              _load();
                            }
                          } catch (e) {
                            if (mounted) showToast(context, e.toString(), isError: true);
                          }
                        },
                        child: Text(r['isDead'] == true ? 'Reopen' : 'Dead'),
                      ),
                      ElevatedButton(
                        onPressed: () => widget.onRegisterStudent(r),
                        child: const Text('Registration'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOnlineList() {
    if (_online.isEmpty) {
      return const EmptyState(icon: Icons.public_outlined, title: 'No online enquiries found');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: _online.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final r = _online[i];
          final converted = r['convertedToEnquiry'] == true || r['convertedToStudent'] == true;
          return FadeSlideEntrance(
            index: i,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text((r['name'] ?? '').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      ),
                      if (converted) const StatusBadge(label: 'Registered', variant: BadgeVariant.success),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Phone: ${r['phone'] ?? '—'} · Course: ${r['course'] ?? '—'} · ${fmtDate(r['createdAt'])}',
                    style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                  ),
                  if (!converted) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton(
                          onPressed: () async {
                            try {
                              await ApiClient.instance.post('${Endpoints.onlineEnquiries}/${r['_id'] ?? r['id']}/convert');
                              if (mounted) {
                                showToast(context, 'Converted to walk-in enquiry');
                                _load();
                              }
                            } catch (e) {
                              if (mounted) showToast(context, e.toString(), isError: true);
                            }
                          },
                          child: const Text('Convert'),
                        ),
                        ElevatedButton(
                          onPressed: () => widget.onRegisterStudent({
                            ...r,
                            'mobile': r['phone'] ?? '',
                            'address': r['location'] ?? '',
                          }),
                          child: const Text('Registration'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSeminarLeadsList() {
    if (_seminarLeads.isEmpty) {
      return const EmptyState(icon: Icons.qr_code_2_rounded, title: 'No seminar leads yet');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: _seminarLeads.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final r = _seminarLeads[i];
          final converted = r['convertedToEnquiry'] == true;
          return FadeSlideEntrance(
            index: i,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text((r['name'] ?? 'Participant').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      ),
                      if (converted) const StatusBadge(label: 'Converted', variant: BadgeVariant.success),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Phone: ${r['phone'] ?? '—'} · Course: ${r['courseInterest'] ?? '—'} · Form: ${r['seminarForm']?['title'] ?? '—'}',
                    style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                  ),
                  if (!converted) ...[
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: () async {
                        try {
                          await ApiClient.instance.post('${Endpoints.seminarForms}/responses/${r['_id'] ?? r['id']}/convert');
                          if (mounted) {
                            showToast(context, 'Converted to enquiry');
                            _load();
                          }
                        } catch (e) {
                          if (mounted) showToast(context, e.toString(), isError: true);
                        }
                      },
                      child: const Text('Convert'),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
