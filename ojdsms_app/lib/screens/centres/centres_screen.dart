import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';

class CentresScreen extends StatefulWidget {
  const CentresScreen({super.key});

  @override
  State<CentresScreen> createState() => _CentresScreenState();
}

class _CentresScreenState extends State<CentresScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  List<Map<String, dynamic>> _centres = [];
  List<Map<String, dynamic>> _placements = [];
  List<Map<String, dynamic>> _trainings = [];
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
        ApiClient.instance.get(Endpoints.centres),
        ApiClient.instance.get(Endpoints.placements),
        ApiClient.instance.get(Endpoints.interviewTraining),
      ]);
      List<Map<String, dynamic>> asList(dynamic v) =>
          ((v is Map ? v['data'] : v) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        _centres = asList(results[0]);
        _placements = asList(results[1]);
        _trainings = asList(results[2]);
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addCentre() async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    bool saving = false;

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: 'New Centre / Branch',
          subtitle: 'Register a new study centre location',
          icon: Icons.business_outlined,
          maxWidth: 420,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty || codeCtrl.text.trim().isEmpty) {
                        showToast(context, 'Enter Centre Name and Branch Code', isError: true);
                        return;
                      }
                      setLocal(() => saving = true);
                      try {
                        await ApiClient.instance.post(Endpoints.centres, {
                          'name': nameCtrl.text.trim(),
                          'branchCode': codeCtrl.text.trim().toUpperCase(),
                          'contact': phoneCtrl.text.trim(),
                          'address': addrCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showToast(context, 'Centre added');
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
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Centre Name *')),
              const SizedBox(height: 12),
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Branch Code *')),
              const SizedBox(height: 12),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Contact')),
              const SizedBox(height: 12),
              TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Address')),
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
                Tab(text: 'Centres (${_centres.length})'),
                Tab(text: 'Placements (${_placements.length})'),
                Tab(text: 'Interviews (${_trainings.length})'),
              ],
            ),
            actions: [
              ElevatedButton.icon(
                onPressed: _addCentre,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add Centre'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading centres...')
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _centres.isEmpty
                          ? const EmptyState(icon: Icons.business_outlined, title: 'No centres configured')
                          : ListView.separated(
                              itemCount: _centres.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final c = _centres[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${c['name'] ?? ''} (${c['branchCode'] ?? ''})', style: const TextStyle(fontWeight: FontWeight.w800)),
                                      subtitle: Text('${c['address'] ?? '—'} · ${c['contact'] ?? '—'}'),
                                      trailing: StatusBadge(label: c['isActive'] == false ? 'Inactive' : 'Active', variant: BadgeVariant.success),
                                    ),
                                  ),
                                );
                              },
                            ),
                      _placements.isEmpty
                          ? const EmptyState(icon: Icons.work_outline, title: 'No placements recorded')
                          : ListView.separated(
                              itemCount: _placements.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final p = _placements[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${p['studentName'] ?? ''} → ${p['company'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                      subtitle: Text('${p['post'] ?? ''} · ${fmtDate(p['dateOfJoining'])}'),
                                      trailing: StatusBadge(label: fmtMoney(p['salary']), variant: BadgeVariant.success),
                                    ),
                                  ),
                                );
                              },
                            ),
                      _trainings.isEmpty
                          ? const EmptyState(icon: Icons.mic_none_outlined, title: 'No interview trainings yet')
                          : ListView.separated(
                              itemCount: _trainings.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final t = _trainings[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${t['studentName'] ?? ''} · ${t['topic'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                      subtitle: Text('Trainer: ${t['trainerName'] ?? '—'} · ${fmtDate(t['trainingDate'])}'),
                                      trailing: StatusBadge(label: '${t['status'] ?? 'Scheduled'}', variant: BadgeVariant.info),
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
