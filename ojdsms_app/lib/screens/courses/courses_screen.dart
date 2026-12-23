import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/common_widgets.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.instance.get(Endpoints.courses);
      if (!mounted) return;
      setState(() {
        _courses = ((res is Map ? res['data'] : res) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([Map<String, dynamic>? existing]) async {
    final nameCtrl = TextEditingController(text: (existing?['name'] ?? '').toString());
    final fullCtrl = TextEditingController(text: (existing?['fullName'] ?? '').toString());
    final catCtrl = TextEditingController(text: (existing?['category'] ?? 'General').toString());
    final durCtrl = TextEditingController(text: (existing?['duration'] ?? '6 Months').toString());
    final feeCtrl = TextEditingController(text: '${existing?['fee'] ?? 0}');
    final discCtrl = TextEditingController(text: '${existing?['discount'] ?? 0}');
    final dpCtrl = TextEditingController(text: '${existing?['admissionFee'] ?? 0}');
    final emiCtrl = TextEditingController(text: '${existing?['noOfInstallment'] ?? 1}');
    final examCtrl = TextEditingController(text: '${existing?['examFee'] ?? 0}');
    final regCtrl = TextEditingController(text: '${existing?['registrationFee'] ?? 0}');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Create Course' : 'Edit Course: ${existing['name']}'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Course Name *')),
                const SizedBox(height: 10),
                TextField(controller: fullCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'Category'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: durCtrl, decoration: const InputDecoration(labelText: 'Duration'))),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: feeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Course Fee (₹)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: discCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Discount (₹)'))),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: dpCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Down Payment (₹)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: emiCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'No. of EMIs'))),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: examCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Exam Fee (₹)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: regCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Reg. Fee (₹)'))),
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
              if (nameCtrl.text.trim().isEmpty) return;
              final fee = num.tryParse(feeCtrl.text) ?? 0;
              final disc = num.tryParse(discCtrl.text) ?? 0;
              final payload = {
                'name': nameCtrl.text.trim(),
                'fullName': fullCtrl.text.trim(),
                'category': catCtrl.text.trim().isEmpty ? 'General' : catCtrl.text.trim(),
                'duration': durCtrl.text.trim(),
                'fee': fee,
                'discount': disc,
                'actualFee': (fee - disc).clamp(0, double.infinity),
                'admissionFee': num.tryParse(dpCtrl.text) ?? 0,
                'noOfInstallment': int.tryParse(emiCtrl.text) ?? 1,
                'examFee': num.tryParse(examCtrl.text) ?? 0,
                'registrationFee': num.tryParse(regCtrl.text) ?? 0,
              };
              try {
                if (existing == null) {
                  await ApiClient.instance.post(Endpoints.courses, payload);
                } else {
                  await ApiClient.instance.put('${Endpoints.courses}/${existing['_id'] ?? existing['id']}', payload);
                }
                Navigator.pop(ctx);
                showToast(context, 'Course saved');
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

  Future<void> _openStructure(Map<String, dynamic> course) async {
    final cid = course['_id'] ?? course['id'];
    Map<String, dynamic>? struct;
    try {
      final res = await ApiClient.instance.get('${Endpoints.courses}/$cid/structure');
      if (res is Map) struct = Map<String, dynamic>.from(res);
    } catch (e) {
      showToast(context, e.toString(), isError: true);
      return;
    }
    if (!mounted) return;
    final mods = ((struct?['modules'] as List?) ?? []).cast<Map>();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${course['name']} — Syllabus (${mods.length} modules)'),
        content: SizedBox(
          width: 480,
          child: mods.isEmpty
              ? const EmptyState(icon: Icons.layers_outlined, title: 'No modules added yet')
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: mods.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final m = mods[i];
                      final topics = ((m['topics'] as List?) ?? []).cast<Map>();
                      return AppCard(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('M${m['moduleNumber'] ?? i + 1}: ${m['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            if (topics.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              for (final t in topics)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text('• ${t['name'] ?? ''}', style: const TextStyle(fontSize: 12.5)),
                                ),
                            ],
                          ],
                        ),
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
              Text('Courses (${_courses.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ElevatedButton.icon(onPressed: () => _openEditor(), icon: const Icon(Icons.add, size: 16), label: const Text('New Course')),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading()
                : _courses.isEmpty
                    ? const EmptyState(icon: Icons.menu_book_outlined, title: 'No courses available yet')
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = constraints.maxWidth >= 1000 ? 3 : constraints.maxWidth >= 650 ? 2 : 1;
                            return GridView.builder(
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 1.4,
                              ),
                              itemCount: _courses.length,
                              itemBuilder: (_, i) {
                                final c = _courses[i];
                                return AppCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          StatusBadge(label: (c['category'] ?? 'General').toString(), variant: BadgeVariant.info),
                                          StatusBadge(
                                            label: c['isActive'] == false ? 'Inactive' : 'Active',
                                            variant: c['isActive'] == false ? BadgeVariant.danger : BadgeVariant.success,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text((c['name'] ?? '').toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                      if ((c['fullName'] ?? '').toString().isNotEmpty)
                                        Text((c['fullName']).toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                                      const Spacer(),
                                      Text('${c['duration'] ?? '—'} · ${c['noOfSemester'] ?? 1} Sem · ${c['noOfInstallment'] ?? 1} EMI', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                                      const SizedBox(height: 4),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(fmtMoney(c['actualFee'] ?? c['fee'] ?? 0), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                                          Row(
                                            children: [
                                              IconButton(tooltip: 'Syllabus', icon: const Icon(Icons.layers_outlined, size: 18), onPressed: () => _openStructure(c)),
                                              IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => _openEditor(c)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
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
