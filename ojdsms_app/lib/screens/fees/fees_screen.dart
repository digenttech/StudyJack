import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/date_input_field.dart';

class FeesScreen extends StatefulWidget {
  final int initialTab;
  const FeesScreen({super.key, this.initialTab = 0});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabs;
  List<Map<String, dynamic>> _receipts = [];
  List<Map<String, dynamic>> _pending = [];
  List<Map<String, dynamic>> _txns = [];
  List<Map<String, dynamic>> _coupons = [];
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this, initialIndex: widget.initialTab.clamp(0, 3));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    List<Map<String, dynamic>> asList(dynamic v, [String? altKey]) {
      final raw = v is Map
          ? ((altKey != null ? v[altKey] : null) ?? v['data'] ?? v['items'])
          : v;
      if (raw is! List) return [];
      return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }

    Future<dynamic> safeGet(String path, {Duration? cacheTtl}) async {
      try {
        return await ApiClient.instance.get(path, cacheTtl: cacheTtl, forceRefresh: cacheTtl == null);
      } catch (e) {
        if (mounted) showToast(context, e.toString(), isError: true);
        return null;
      }
    }

    try {
      final results = await Future.wait([
        safeGet(Endpoints.fees),
        safeGet('${Endpoints.fees}/pending'),
        safeGet(Endpoints.payments),
        safeGet(Endpoints.coupons),
        safeGet(Endpoints.lookups, cacheTtl: const Duration(seconds: 60)),
      ]);
      if (!mounted) return;
      final lk = results[4] is Map ? results[4] as Map : {};
      setState(() {
        if (results[0] != null) _receipts = asList(results[0]);
        if (results[1] != null) _pending = asList(results[1]);
        if (results[2] != null) _txns = asList(results[2], 'transactions');
        if (results[3] != null) _coupons = asList(results[3]);
        if (results[4] != null) {
          _courses = ((lk['courses'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      });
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
    final maxDiscCtrl = TextEditingController(text: '${existing?['maxDiscount'] ?? 0}');
    final minCtrl = TextEditingController(text: '${existing?['minAmount'] ?? 0}');
    final limitCtrl = TextEditingController(text: '${existing?['usageLimit'] ?? 0}');
    final descCtrl = TextEditingController(text: (existing?['description'] ?? '').toString());
    String type = (existing?['discountType'] ?? 'Flat').toString();
    String scope = (existing?['applicableScope'] ?? 'All').toString();
    String courseId = (existing?['course'] is Map ? existing!['course']['_id'] : (existing?['courseId'] ?? existing?['course'] ?? '')).toString();
    String expiresAt = existing?['expiresAt'] != null && existing!['expiresAt'].toString().length >= 10
        ? existing['expiresAt'].toString().substring(0, 10)
        : '';
    bool saving = false;
    String? dialogError;

    const templates = [
      ('Flat ₹500 OFF', 'OJD500', 'Flat', '500', '0', '1000', 'Flat ₹500 fee discount'),
      ('20% Scholarship', 'SCHOLAR20', 'Percent', '20', '1500', '2000', '20% scholarship discount (max ₹1,500)'),
      ('Welcome ₹1,000', 'WELCOME1000', 'Flat', '1000', '0', '5000', 'New admission ₹1,000 off'),
    ];

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppFormDialog(
          title: existing == null ? 'Create Coupon Code' : 'Edit Coupon Code',
          subtitle: 'Apply instant fee discounts at checkout',
          icon: Icons.local_offer_outlined,
          maxWidth: 460,
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final cleanCode = codeCtrl.text.trim().toUpperCase();
                      final discVal = num.tryParse(valCtrl.text.trim()) ?? 0;
                      if (cleanCode.isEmpty) {
                        setLocal(() => dialogError = 'Please enter a coupon code (e.g. SAVE500).');
                        return;
                      }
                      if (discVal <= 0) {
                        setLocal(() => dialogError = 'Please enter a positive discount value.');
                        return;
                      }
                      if (type == 'Percent' && discVal > 100) {
                        setLocal(() => dialogError = 'Percentage discount cannot exceed 100%.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        dialogError = null;
                      });
                      final payload = {
                        'code': cleanCode,
                        'discountType': type,
                        'discountValue': discVal,
                        'maxDiscount': num.tryParse(maxDiscCtrl.text.trim()) ?? 0,
                        'minAmount': num.tryParse(minCtrl.text.trim()) ?? 0,
                        'usageLimit': int.tryParse(limitCtrl.text.trim()) ?? 0,
                        'applicableScope': scope,
                        'courseId': scope == 'Course' && courseId.isNotEmpty ? courseId : null,
                        'expiresAt': expiresAt.isEmpty ? null : expiresAt,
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
                          showToast(context, existing == null ? 'Coupon $cleanCode created' : 'Coupon $cleanCode updated');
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
              child: Text(saving ? 'Saving...' : 'Save Coupon'),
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
              if (existing == null) ...[
                Text(
                  'Quick Presets',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Theme.of(ctx).hintColor),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in templates)
                      ActionChip(
                        label: Text(t.$1, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                        onPressed: () {
                          setLocal(() {
                            codeCtrl.text = t.$2;
                            type = t.$3;
                            valCtrl.text = t.$4;
                            maxDiscCtrl.text = t.$5;
                            minCtrl.text = t.$6;
                            descCtrl.text = t.$7;
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Coupon Code * (e.g. SAVE500)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: type,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Discount Type'),
                      items: const [
                        DropdownMenuItem(value: 'Flat', child: Text('Flat (₹)')),
                        DropdownMenuItem(value: 'Percent', child: Text('Percent (%)')),
                      ],
                      onChanged: (v) => setLocal(() => type = v ?? 'Flat'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: valCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: type == 'Percent' ? 'Percent (%) *' : 'Amount (₹) *'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: minCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Min Amount (₹)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: maxDiscCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Max Discount (₹)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: scope,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Applies To'),
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All Courses')),
                        DropdownMenuItem(value: 'Course', child: Text('Specific Course')),
                      ],
                      onChanged: (v) => setLocal(() => scope = v ?? 'All'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: limitCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Usage Limit (0=∞)'),
                    ),
                  ),
                ],
              ),
              if (scope == 'Course' && _courses.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _courses.any((c) => c['_id'].toString() == courseId) ? courseId : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Select Course'),
                  items: _courses
                      .map((c) => DropdownMenuItem(value: c['_id'].toString(), child: Text((c['name'] ?? '').toString(), overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setLocal(() => courseId = v ?? ''),
                ),
              ],
              const SizedBox(height: 12),
              DateInputField(
                label: 'Expiry Date (Optional)',
                value: expiresAt,
                onChanged: (v) => setLocal(() => expiresAt = v),
              ),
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
                          ? const Align(
                              alignment: Alignment.topCenter,
                              child: EmptyState(icon: Icons.receipt_long_outlined, title: 'No fee receipts yet'),
                            )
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
                          ? const Align(
                              alignment: Alignment.topCenter,
                              child: EmptyState(icon: Icons.check_circle_outline, title: 'No pending fee accounts'),
                            )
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
                          ? const Align(
                              alignment: Alignment.topCenter,
                              child: EmptyState(icon: Icons.account_balance_outlined, title: 'No payment transactions yet'),
                            )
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
                      Column(
                        children: [
                          AppCard(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            borderColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.35),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Discount Coupon Codes',
                                        style: TextStyle(fontFamily: AppTheme.displayFont, fontSize: 15.5, fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        '${_coupons.length} coupon${_coupons.length == 1 ? '' : 's'} configured',
                                        style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                                      ),
                                    ],
                                  ),
                                ),
                                ElevatedButton.icon(
                                  onPressed: () => _openCouponEditor(),
                                  icon: const Icon(Icons.add_rounded, size: 17),
                                  label: const Text('Create Coupon'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: _coupons.isEmpty
                                ? Align(
                                    alignment: Alignment.topCenter,
                                    child: EmptyState(
                                      icon: Icons.local_offer_outlined,
                                      title: 'No coupon codes created yet',
                                      subtitle: 'Create flat or percentage discounts with quick presets.',
                                      action: ElevatedButton.icon(
                                        onPressed: () => _openCouponEditor(),
                                        icon: const Icon(Icons.add_rounded, size: 16),
                                        label: const Text('Create First Coupon'),
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    itemCount: _coupons.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                                    itemBuilder: (_, i) {
                                      final c = _coupons[i];
                                      final id = c['_id'] ?? c['id'];
                                      final code = (c['code'] ?? '').toString();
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
                                                      runSpacing: 4,
                                                      crossAxisAlignment: WrapCrossAlignment.center,
                                                      children: [
                                                        Text(
                                                          code,
                                                          style: const TextStyle(
                                                            fontFamily: AppTheme.displayFont,
                                                            fontWeight: FontWeight.w700,
                                                            fontSize: 15.5,
                                                            letterSpacing: 0.4,
                                                          ),
                                                        ),
                                                        StatusBadge(
                                                          label: active ? 'Active' : 'Disabled',
                                                          variant: active ? BadgeVariant.success : BadgeVariant.danger,
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      '${c['discountType'] == 'Percent' ? '${c['discountValue']}% OFF' : '${fmtMoney(c['discountValue'])} OFF'} · Min: ${fmtMoney(c['minAmount'])} · Used: ${c['usedCount'] ?? 0}',
                                                      style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Copy Code',
                                                onPressed: () {
                                                  Clipboard.setData(ClipboardData(text: code));
                                                  showToast(context, 'Coupon $code copied');
                                                },
                                                icon: const Icon(Icons.copy_rounded, size: 18),
                                              ),
                                              IconButton(
                                                tooltip: 'Edit',
                                                onPressed: () => _openCouponEditor(c),
                                                icon: const Icon(Icons.edit_outlined, size: 18),
                                              ),
                                              IconButton(
                                                tooltip: active ? 'Disable' : 'Enable',
                                                onPressed: () async {
                                                  await ApiClient.instance.patch('${Endpoints.coupons}/$id/status', {'isActive': !active});
                                                  _load();
                                                },
                                                icon: Icon(active ? Icons.toggle_on_rounded : Icons.toggle_off_outlined, size: 26, color: active ? AppColors.success : null),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete',
                                                onPressed: () async {
                                                  if (await confirmDialog(context, title: 'Delete Coupon', message: 'Delete coupon "$code"?', danger: true)) {
                                                    await ApiClient.instance.delete('${Endpoints.coupons}/$id');
                                                    if (mounted) showToast(context, 'Coupon deleted');
                                                    _load();
                                                  }
                                                },
                                                icon: const Icon(Icons.delete_outline, size: 19),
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
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
