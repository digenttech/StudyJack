import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/date_input_field.dart';

class FeesScreen extends StatefulWidget {
  const FeesScreen({super.key});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  List<Map<String, dynamic>> _receipts = [];
  List<Map<String, dynamic>> _pending = [];
  List<Map<String, dynamic>> _txns = [];
  List<Map<String, dynamic>> _coupons = [];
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
        ApiClient.instance.get(Endpoints.fees),
        ApiClient.instance.get('${Endpoints.fees}/pending'),
        ApiClient.instance.get(Endpoints.payments),
        ApiClient.instance.get(Endpoints.coupons),
      ]);
      if (!mounted) return;
      List<Map<String, dynamic>> asList(dynamic v) =>
          ((v is Map ? v['data'] : v) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      setState(() {
        _receipts = asList(results[0]);
        _pending = asList(results[1]);
        _txns = asList(results[2]);
        _coupons = asList(results[3]);
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCollectFee() async {
    final codeCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final remarkCtrl = TextEditingController();
    String feeType = 'InstallmentAmount';
    String mode = 'Cash';
    String recDate = toInputDate();
    Map<String, dynamic>? stuData;
    String courseId = '';
    bool saving = false;

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cfs = ((stuData?['courseFees'] as List?) ?? []).cast<Map>();
          return AppFormDialog(
            title: 'Collect Fee',
            subtitle: 'Fetch student & generate receipt',
            icon: Icons.receipt_long_outlined,
            maxWidth: 480,
            actions: [
              OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        final amt = num.tryParse(amtCtrl.text.trim()) ?? 0;
                        if (stuData == null || courseId.isEmpty || amt <= 0) {
                          showToast(context, 'Fetch student, select course and enter valid amount', isError: true);
                          return;
                        }
                        setLocal(() => saving = true);
                        try {
                          await ApiClient.instance.post(Endpoints.fees, {
                            'studentId': stuData!['student']?['_id'] ?? stuData!['_id'],
                            'courseId': courseId,
                            'feeType': feeType,
                            'amountPaid': amt,
                            'paymentMode': mode,
                            'receivedDate': recDate,
                            'remark': remarkCtrl.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            showToast(context, 'Fee collected & receipt generated');
                            _load();
                          }
                        } catch (e) {
                          if (mounted) showToast(context, e.toString(), isError: true);
                        } finally {
                          if (ctx.mounted) setLocal(() => saving = false);
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Collect & Save'),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        decoration: const InputDecoration(labelText: 'Student Code * (e.g. STU260001)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        try {
                          final res = await ApiClient.instance.get('${Endpoints.fees}/student/${codeCtrl.text.trim()}');
                          if (res is Map && ctx.mounted) {
                            final fees = ((res['courseFees'] as List?) ?? []).cast<Map>();
                            setLocal(() {
                              stuData = Map<String, dynamic>.from(res);
                              courseId = fees.isNotEmpty ? (fees.first['courseId'] ?? fees.first['course']?['_id'] ?? '').toString() : '';
                            });
                          }
                        } catch (e) {
                          if (mounted) showToast(context, e.toString(), isError: true);
                        }
                      },
                      child: const Text('Fetch'),
                    ),
                  ],
                ),
                if (stuData != null) ...[
                  const SizedBox(height: 12),
                  AppCard(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      'Student: ${stuData!['student']?['name'] ?? stuData!['name'] ?? '—'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: cfs.any((cf) => (cf['courseId'] ?? cf['course']?['_id']).toString() == courseId) ? courseId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Course *'),
                    items: cfs
                        .map(
                          (cf) => DropdownMenuItem(
                            value: (cf['courseId'] ?? cf['course']?['_id']).toString(),
                            child: Text(
                              '${cf['course']?['name'] ?? cf['courseName'] ?? 'Course'} (Due ${fmtMoney(cf['outstandingAmt'])})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setLocal(() => courseId = v ?? ''),
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: feeType,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Fee Type'),
                  items: const [
                    DropdownMenuItem(value: 'DownPayment', child: Text('Down Payment')),
                    DropdownMenuItem(value: 'InstallmentAmount', child: Text('Installment / EMI')),
                    DropdownMenuItem(value: 'ExamFee', child: Text('Exam Fee')),
                    DropdownMenuItem(value: 'Registration', child: Text('Registration')),
                    DropdownMenuItem(value: 'Settlement', child: Text('Full Settlement')),
                  ],
                  onChanged: (v) => setLocal(() => feeType = v ?? 'InstallmentAmount'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amtCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Amount (₹) *'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: mode,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Mode'),
                        items: const ['Cash', 'UPI', 'Card', 'Bank Transfer']
                            .map((m) => DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) => setLocal(() => mode = v ?? 'Cash'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DateInputField(label: 'Received Date', value: recDate, onChanged: (v) => setLocal(() => recDate = v)),
                const SizedBox(height: 12),
                TextField(controller: remarkCtrl, decoration: const InputDecoration(labelText: 'Remark')),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openCouponEditor([Map<String, dynamic>? existing]) async {
    final codeCtrl = TextEditingController(text: (existing?['code'] ?? '').toString());
    final valCtrl = TextEditingController(text: '${existing?['discountValue'] ?? 500}');
    final minCtrl = TextEditingController(text: '${existing?['minAmount'] ?? 0}');
    final descCtrl = TextEditingController(text: (existing?['description'] ?? '').toString());
    String type = (existing?['discountType'] ?? 'Flat').toString();

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: existing == null ? 'New Coupon' : 'Edit Coupon',
          subtitle: 'Create discount codes for fee collection',
          icon: Icons.local_offer_outlined,
          maxWidth: 420,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final payload = {
                  'code': codeCtrl.text.trim().toUpperCase(),
                  'discountType': type,
                  'discountValue': num.tryParse(valCtrl.text) ?? 0,
                  'minAmount': num.tryParse(minCtrl.text) ?? 0,
                  'description': descCtrl.text.trim(),
                };
                try {
                  if (existing == null) {
                    await ApiClient.instance.post(Endpoints.coupons, payload);
                  } else {
                    await ApiClient.instance.put('${Endpoints.coupons}/${existing['_id'] ?? existing['id']}', payload);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    showToast(context, 'Coupon saved');
                    _load();
                  }
                } catch (e) {
                  if (mounted) showToast(context, e.toString(), isError: true);
                }
              },
              child: const Text('Save'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Coupon Code *')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Discount Type'),
                items: const [
                  DropdownMenuItem(value: 'Flat', child: Text('Flat (₹)')),
                  DropdownMenuItem(value: 'Percent', child: Text('Percent (%)')),
                ],
                onChanged: (v) => setLocal(() => type = v ?? 'Flat'),
              ),
              const SizedBox(height: 12),
              TextField(controller: valCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Discount Value *')),
              const SizedBox(height: 12),
              TextField(controller: minCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minimum Amount (₹)')),
              const SizedBox(height: 12),
              TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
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
                Tab(text: 'Receipts (${_receipts.length})'),
                Tab(text: 'Pending (${_pending.length})'),
                Tab(text: 'Settlements (${_txns.length})'),
                Tab(text: 'Coupons (${_coupons.length})'),
              ],
            ),
            actions: [
              OutlinedButton.icon(
                onPressed: () => _openCouponEditor(),
                icon: const Icon(Icons.local_offer_outlined, size: 15),
                label: const Text('Coupon'),
              ),
              ElevatedButton.icon(
                onPressed: _openCollectFee,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Collect Fee'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading fees...')
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _receipts.isEmpty
                          ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'No fee receipts yet')
                          : ListView.separated(
                              itemCount: _receipts.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final r = _receipts[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${r['receiptNo'] ?? '—'} · ${r['studentName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                              Text(
                                                '${r['courseName'] ?? ''} · ${r['feeType'] ?? ''} · ${r['paymentMode'] ?? 'Cash'} · ${fmtDate(r['receivedDate'])}',
                                                style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StatusBadge(label: fmtMoney(r['totalAmount']), variant: BadgeVariant.success),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                      _pending.isEmpty
                          ? const EmptyState(icon: Icons.check_circle_outline, title: 'No pending fee accounts')
                          : ListView.separated(
                              itemCount: _pending.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final p = _pending[i];
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${p['name'] ?? p['studentName'] ?? 'Student'} (${p['studentCode'] ?? ''})', style: const TextStyle(fontWeight: FontWeight.w800)),
                                              Text(
                                                'Mobile: ${p['mobile'] ?? '—'} · Paid: ${fmtMoney(p['totalPaid'] ?? p['totalAmountPaid'] ?? 0)}',
                                                style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StatusBadge(label: 'Due ${fmtMoney(p['outstandingAmt'] ?? p['totalDue'] ?? 0)}', variant: BadgeVariant.warning),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                      _txns.isEmpty
                          ? const EmptyState(icon: Icons.account_balance_outlined, title: 'No payment transactions yet')
                          : ListView.separated(
                              itemCount: _txns.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final t = _txns[i];
                                final st = (t['status'] ?? 'Created').toString();
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${t['txnRef'] ?? '—'} · ${t['studentName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                              Text(
                                                '${t['courseName'] ?? ''} · ${t['paymentMode'] ?? ''} · ${fmtDate(t['createdAt'])}',
                                                style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(fmtMoney(t['totalAmount'] ?? t['amount']), style: const TextStyle(fontWeight: FontWeight.w800)),
                                            StatusBadge(
                                              label: st,
                                              variant: st == 'Paid' ? BadgeVariant.success : st == 'Failed' ? BadgeVariant.danger : BadgeVariant.warning,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                      _coupons.isEmpty
                          ? const EmptyState(icon: Icons.local_offer_outlined, title: 'No coupons created')
                          : ListView.separated(
                              itemCount: _coupons.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final c = _coupons[i];
                                final id = c['_id'] ?? c['id'];
                                final active = c['isActive'] != false;
                                return FadeSlideEntrance(
                                  index: i,
                                  child: AppCard(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: 8,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Text((c['code'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                                  StatusBadge(label: active ? 'Active' : 'Disabled', variant: active ? BadgeVariant.success : BadgeVariant.danger),
                                                ],
                                              ),
                                              Text(
                                                '${c['discountType'] == 'Percent' ? '${c['discountValue']}% OFF' : '${fmtMoney(c['discountValue'])} OFF'} · Min: ${fmtMoney(c['minAmount'])} · Used: ${c['usedCount'] ?? 0}',
                                                style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: active ? 'Disable' : 'Enable',
                                          onPressed: () async {
                                            await ApiClient.instance.patch('${Endpoints.coupons}/$id/status', {'isActive': !active});
                                            _load();
                                          },
                                          icon: Icon(active ? Icons.toggle_on : Icons.toggle_off, size: 28),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete',
                                          onPressed: () async {
                                            await ApiClient.instance.delete('${Endpoints.coupons}/$id');
                                            _load();
                                          },
                                          icon: const Icon(Icons.delete_outline, size: 20),
                                        ),
                                      ],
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
