import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _years = [];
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
        ApiClient.instance.get(Endpoints.users),
        ApiClient.instance.get(Endpoints.finYears),
      ]);
      List<Map<String, dynamic>> asList(dynamic v) =>
          ((v is Map ? v['data'] : v) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        _users = asList(results[0]);
        _years = asList(results[1]);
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
              Tab(text: 'Users (${_users.length})'),
              Tab(text: 'Financial Years (${_years.length})'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading settings...')
                : TabBarView(
                    controller: _tabs,
                    children: [
                      ListView.separated(
                        itemCount: _users.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final u = _users[i];
                          final active = u['isActive'] != false;
                          return FadeSlideEntrance(
                            index: i,
                            child: AppCard(
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text('${u['name'] ?? ''} (${u['loginName'] ?? ''})', style: const TextStyle(fontWeight: FontWeight.w800)),
                                subtitle: Text('${u['roleType'] ?? ''} · ${u['email'] ?? ''}'),
                                trailing: StatusBadge(label: active ? 'Active' : 'Disabled', variant: active ? BadgeVariant.success : BadgeVariant.danger),
                              ),
                            ),
                          );
                        },
                      ),
                      ListView.separated(
                        itemCount: _years.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final y = _years[i];
                          return FadeSlideEntrance(
                            index: i,
                            child: AppCard(
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text((y['finYear'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
                                trailing: y['isCurrent'] == true
                                    ? const StatusBadge(label: 'Current', variant: BadgeVariant.success)
                                    : OutlinedButton(
                                        onPressed: () async {
                                          await ApiClient.instance.patch('${Endpoints.finYears}/${y['_id'] ?? y['id']}/set-current');
                                          _load();
                                        },
                                        child: const Text('Set Current'),
                                      ),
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
