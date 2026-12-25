import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../services/india_locations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/date_input_field.dart';

class StudentsScreen extends StatefulWidget {
  final Map<String, dynamic>? initialEnquiry;
  final VoidCallback? onEnquiryConsumed;

  const StudentsScreen({super.key, this.initialEnquiry, this.onEnquiryConsumed});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;
  String _search = '';
  String _modeFilter = 'ALL';
  String _statusFilter = 'ALL';

  String _studentStatusOf(Map<String, dynamic> s) {
    final raw = (s['studentStatus'] ?? '').toString().trim();
    if (const ['Running', 'Completed', 'Transfered', 'Dropped'].contains(raw)) return raw;
    return s['isDropped'] == true ? 'Dropped' : 'Running';
  }

  BadgeVariant _statusVariant(String st) {
    switch (st) {
      case 'Running':
        return BadgeVariant.success;
      case 'Completed':
        return BadgeVariant.info;
      case 'Transfered':
        return BadgeVariant.warning;
      case 'Dropped':
        return BadgeVariant.danger;
      default:
        return BadgeVariant.neutral;
    }
  }

  Future<void> _updateStudentStatus(Map<String, dynamic> s, String nextStatus) async {
    final id = s['_id'] ?? s['id'];
    try {
      await ApiClient.instance.patch('${Endpoints.students}/$id/drop', {'status': nextStatus});
      if (mounted) {
        showToast(context, '${s['name'] ?? 'Student'} marked as $nextStatus');
        _load();
      }
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    }
  }

  Future<void> _showFeeSchedule(Map<String, dynamic> s) async {
    final cfs = ((s['courseFees'] as List?) ?? []).cast<Map>();
    await showAppDialog<void>(
      context: context,
      builder: (ctx) => AppFormDialog(
        title: 'Fee Schedule',
        subtitle: '${s['name'] ?? 'Student'} • ${s['studentCode'] ?? ''}',
        icon: Icons.receipt_long_outlined,
        maxWidth: 480,
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
        child: cfs.isEmpty
            ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'No course fee plan assigned')
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < cfs.length; i++) ...[
                    Builder(
                      builder: (_) {
                        final cf = cfs[i];
                        final actual = num.tryParse('${cf['actualFee'] ?? cf['courseFee'] ?? 0}') ?? 0;
                        final paid = num.tryParse('${cf['totalAmountPaid'] ?? 0}') ?? 0;
                        final due = num.tryParse('${cf['outstandingAmt'] ?? 0}') ?? 0;
                        final pct = actual > 0 ? (paid / actual).clamp(0.0, 1.0) : 1.0;
                        return AppCard(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      (cf['course']?['name'] ?? cf['courseName'] ?? 'Course').toString(),
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                                    ),
                                  ),
                                  StatusBadge(
                                    label: due <= 0 ? 'Cleared' : 'Due ${fmtMoney(due)}',
                                    variant: due <= 0 ? BadgeVariant.success : BadgeVariant.warning,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: pct,
                                  minHeight: 6,
                                  backgroundColor: Theme.of(ctx).dividerColor,
                                  color: due <= 0 ? AppColors.success : Theme.of(ctx).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Fee: ${fmtMoney(actual)} · Paid: ${fmtMoney(paid)} · Down: ${fmtMoney(cf['downPayment'] ?? 0)} · EMIs: ${cf['noOfInst'] ?? 1}',
                                style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    if (i < cfs.length - 1) const SizedBox(height: 8),
                  ],
                ],
              ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (widget.initialEnquiry != null && mounted) {
        final enq = widget.initialEnquiry!;
        widget.onEnquiryConsumed?.call();
        _openAdmissionWizard(fromEnquiry: enq);
      }
    });
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get(Endpoints.students, query: {'search': _search, 'limit': 50}),
        ApiClient.instance.get(Endpoints.lookups, cacheTtl: const Duration(seconds: 60)),
      ]);
      if (!mounted) return;
      final sRes = results[0];
      final lk = results[1];
      setState(() {
        _students = parseApiList(sRes);
        _courses = lk is Map ? parseApiList(lk['courses']) : [];
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> _buildFeeEntry(dynamic c) {
    final cid = c is Map ? (c['_id'] ?? c['id']).toString() : c.toString();
    final full = _courses.firstWhere(
      (x) => (x['_id'] ?? x['id']).toString() == cid,
      orElse: () => c is Map ? Map<String, dynamic>.from(c) : <String, dynamic>{},
    );
    return {
      'course': full['_id'] ?? cid,
      'courseName': full['name'] ?? (c is Map ? c['name'] : '') ?? '',
      'courseFee': full['fee'] ?? full['actualFee'] ?? 0,
      'discount': full['discount'] ?? 0,
      'downPayment': full['admissionFee'] ?? 0,
      'noOfInst': full['noOfInstallment'] ?? 1,
      'examFee': full['examFee'] ?? 0,
      'registrationFee': full['registrationFee'] ?? 0,
    };
  }

  Future<void> _openAdmissionWizard({Map<String, dynamic>? fromEnquiry, Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    int step = 1;
    int prevStep = 1;
    String rawDate(dynamic v) => v == null ? '' : v.toString().length >= 10 ? v.toString().substring(0, 10) : '';
    final form = <String, dynamic>{
      'issueDate': existing != null && rawDate(existing['issueDate']).isNotEmpty ? rawDate(existing['issueDate']) : toInputDate(),
      'admissionDate': existing != null && rawDate(existing['admissionDate']).isNotEmpty ? rawDate(existing['admissionDate']) : toInputDate(),
      'batchMode': (existing?['batchMode'] ?? fromEnquiry?['batchMode'] ?? 'Offline').toString(),
      'cccRegNo': (existing?['cccRegNo'] ?? '').toString(),
      'oLevelRegNo': (existing?['oLevelRegNo'] ?? '').toString(),
      'examMonth': (existing?['examMonth'] ?? '').toString(),
      'examYear': (existing?['examYear'] ?? '').toString(),
      'examCentre': (existing?['examCentre'] ?? '').toString(),
      'name': (existing?['name'] ?? fromEnquiry?['name'] ?? '').toString(),
      'dob': existing != null ? rawDate(existing['dob']) : '',
      'gender': (existing?['gender'] ?? 'Male').toString(),
      'category': (existing?['category'] ?? 'General').toString(),
      'qualification': (existing?['qualification'] ?? '12th').toString(),
      'passingYear': (existing?['passingYear'] ?? '').toString(),
      'fatherName': (existing?['fatherName'] ?? fromEnquiry?['fatherName'] ?? '').toString(),
      'occupation': (existing?['occupation'] ?? 'Student').toString(),
      'motherName': (existing?['motherName'] ?? '').toString(),
      'monthlyIncome': (existing?['monthlyIncome'] ?? '').toString(),
      'addressLine1': (existing?['addressLine1'] ?? fromEnquiry?['address'] ?? '').toString(),
      'addressLine2': (existing?['addressLine2'] ?? '').toString(),
      'state': (existing?['state'] ?? 'Uttar Pradesh').toString(),
      'district': (existing?['district'] ?? '').toString(),
      'city': (existing?['city'] ?? '').toString(),
      'pinCode': (existing?['pinCode'] ?? '').toString(),
      'mobile': (existing?['mobile'] ?? fromEnquiry?['mobile'] ?? '').toString(),
      'homePhone': (existing?['homePhone'] ?? '').toString(),
      'otherContact': (existing?['otherContact'] ?? '').toString(),
      'email': (existing?['email'] ?? fromEnquiry?['email'] ?? '').toString(),
      'nielitEmail': (existing?['nielitEmail'] ?? '').toString(),
      'nielitPassword': (existing?['nielitPassword'] ?? '').toString(),
      'portalPassword': '',
      'enquiry': existing?['enquiry'] ?? fromEnquiry?['_id'] ?? fromEnquiry?['id'],
      'courseFees': isEdit
          ? ((existing['courseFees'] as List?) ?? []).map((cf) {
              final m = cf is Map ? Map<String, dynamic>.from(cf) : <String, dynamic>{};
              final cObj = m['course'];
              return <String, dynamic>{
                'course': cObj is Map ? (cObj['_id'] ?? cObj['id']) : cObj,
                'courseName': cObj is Map ? (cObj['name'] ?? '') : (m['courseName'] ?? ''),
                'courseFee': m['courseFee'] ?? m['actualFee'] ?? 0,
                'discount': m['discount'] ?? 0,
                'downPayment': m['downPayment'] ?? 0,
                'noOfInst': m['noOfInst'] ?? 1,
                'examFee': m['examFee'] ?? 0,
                'registrationFee': m['registrationFee'] ?? 0,
              };
            }).toList()
          : ((fromEnquiry?['courses'] as List?) ?? []).map(_buildFeeEntry).toList(),
    };

    List<String> states = List.of(IndiaLocations.fallbackStates);
    List<String> districts = [];
    List<String> cities = [];
    bool pinBusy = false;
    bool saving = false;
    bool locationsStarted = false;

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          if (!locationsStarted) {
            locationsStarted = true;
            IndiaLocations.fetchStates().then((s) {
              if (!ctx.mounted) return;
              if (s.isNotEmpty) setLocal(() => states = s);
            });
            IndiaLocations.fetchDistricts(form['state'].toString()).then((d) {
              if (!ctx.mounted) return;
              if (d.isNotEmpty) setLocal(() => districts = d);
            });
            IndiaLocations.fetchCities(form['state'].toString()).then((c) {
              if (!ctx.mounted) return;
              if (c.isNotEmpty) setLocal(() => cities = c);
            });
          }

          void goToStep(int next) {
            if (next == step) return;
            setLocal(() {
              prevStep = step;
              step = next;
            });
          }

          Future<void> onStateChanged(String nextState) async {
            setLocal(() {
              form['state'] = nextState;
              form['district'] = '';
              form['city'] = '';
              districts = [];
              cities = [];
            });
            final d = await IndiaLocations.fetchDistricts(nextState);
            final c = await IndiaLocations.fetchCities(nextState);
            if (!ctx.mounted) return;
            setLocal(() {
              districts = d;
              cities = c;
            });
          }

          Future<void> onPinChanged(String raw) async {
            final clean = raw.replaceAll(RegExp(r'\D'), '');
            form['pinCode'] = clean.length > 6 ? clean.substring(0, 6) : clean;
            if (form['pinCode'].toString().length != 6) return;
            setLocal(() => pinBusy = true);
            final info = await IndiaLocations.lookupPincode(form['pinCode'].toString());
            if (!ctx.mounted) return;
            setLocal(() {
              pinBusy = false;
              if (info != null) {
                form['state'] = info.state;
                form['district'] = info.district;
                form['city'] = info.district;
                if (!districts.contains(info.district)) districts = [info.district, ...districts];
                for (final city in info.cities) {
                  if (!cities.contains(city)) cities = [city, ...cities];
                }
              }
            });
          }

          final fees = form['courseFees'] as List<Map<String, dynamic>>;
          final goingForward = step >= prevStep;

          Widget buildStepContent() {
            switch (step) {
              case 1:
                return Column(
                  key: const ValueKey(1),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DateInputField(
                            label: 'Form Issue Date',
                            required: true,
                            value: form['issueDate'].toString(),
                            onChanged: (v) => setLocal(() => form['issueDate'] = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DateInputField(
                            label: 'Admission Date',
                            required: true,
                            value: form['admissionDate'].toString(),
                            onChanged: (v) => setLocal(() => form['admissionDate'] = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: form['batchMode'].toString(),
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Batch Mode *'),
                      items: const [
                        DropdownMenuItem(value: 'Offline', child: Text('Offline Batch')),
                        DropdownMenuItem(value: 'Online', child: Text('Online Batch')),
                      ],
                      onChanged: (v) => setLocal(() => form['batchMode'] = v ?? 'Offline'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['cccRegNo'].toString(),
                      decoration: const InputDecoration(labelText: 'CCC Reg. No'),
                      onChanged: (v) => form['cccRegNo'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['oLevelRegNo'].toString(),
                      decoration: const InputDecoration(labelText: 'O Level Reg. No'),
                      onChanged: (v) => form['oLevelRegNo'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['examCentre'].toString(),
                      decoration: const InputDecoration(labelText: 'Exam Centre'),
                      onChanged: (v) => form['examCentre'] = v,
                    ),
                  ],
                );
              case 2:
                return Column(
                  key: const ValueKey(2),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      initialValue: form['name'].toString(),
                      decoration: const InputDecoration(labelText: 'Student Name *'),
                      onChanged: (v) => form['name'] = v,
                    ),
                    const SizedBox(height: 12),
                    DateInputField(
                      label: 'Date of Birth',
                      value: form['dob'].toString(),
                      onChanged: (v) => setLocal(() => form['dob'] = v),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: form['gender'].toString(),
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Gender'),
                            items: const ['Male', 'Female', 'Other']
                                .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                                .toList(),
                            onChanged: (v) => setLocal(() => form['gender'] = v ?? 'Male'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: form['category'].toString(),
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Category'),
                            items: const ['General', 'OBC', 'SC', 'ST', 'EWS']
                                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                                .toList(),
                            onChanged: (v) => setLocal(() => form['category'] = v ?? 'General'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['fatherName'].toString(),
                      decoration: const InputDecoration(labelText: 'Father Name'),
                      onChanged: (v) => form['fatherName'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['motherName'].toString(),
                      decoration: const InputDecoration(labelText: 'Mother Name'),
                      onChanged: (v) => form['motherName'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['qualification'].toString(),
                      decoration: const InputDecoration(labelText: 'Qualification'),
                      onChanged: (v) => form['qualification'] = v,
                    ),
                  ],
                );
              case 3:
                return Column(
                  key: const ValueKey(3),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      initialValue: form['addressLine1'].toString(),
                      decoration: const InputDecoration(labelText: 'Address Line 1'),
                      onChanged: (v) => form['addressLine1'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['addressLine2'].toString(),
                      decoration: const InputDecoration(labelText: 'Address Line 2'),
                      onChanged: (v) => form['addressLine2'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['pinCode'].toString(),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: pinBusy ? 'Pin Code (Checking...)' : 'Pin Code (6-digit auto-fill)',
                      ),
                      onChanged: onPinChanged,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: states.contains(form['state']) ? form['state'].toString() : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'State'),
                      items: states
                          .map((s) => DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) onStateChanged(v);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: districts.contains(form['district']) ? form['district'].toString() : null,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'District'),
                            items: districts
                                .map((d) => DropdownMenuItem(value: d, child: Text(d, overflow: TextOverflow.ellipsis)))
                                .toList(),
                            onChanged: (v) => setLocal(() => form['district'] = v ?? ''),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: cities.contains(form['city']) ? form['city'].toString() : null,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'City'),
                            items: cities
                                .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))
                                .toList(),
                            onChanged: (v) => setLocal(() => form['city'] = v ?? ''),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['mobile'].toString(),
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Mobile (Student) *'),
                      onChanged: (v) => form['mobile'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['email'].toString(),
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                      onChanged: (v) => form['email'] = v,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: form['portalPassword'].toString(),
                      decoration: const InputDecoration(labelText: 'Portal Password (Optional)'),
                      onChanged: (v) => form['portalPassword'] = v,
                    ),
                  ],
                );
              default:
                return Column(
                  key: const ValueKey(4),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: fees.isEmpty ? 'Select a course...' : '+ Add another course...',
                      ),
                      items: _courses
                          .map(
                            (c) => DropdownMenuItem(
                              value: c['_id'].toString(),
                              child: Text(
                                '${c['name']} (${fmtMoney(c['actualFee'] ?? c['fee'] ?? 0)})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (cid) {
                        if (cid == null) return;
                        if (fees.any((f) => f['course'].toString() == cid)) return;
                        setLocal(() => fees.add(_buildFeeEntry(cid)));
                      },
                    ),
                    const SizedBox(height: 12),
                    if (fees.isEmpty)
                      const EmptyState(
                        icon: Icons.menu_book_outlined,
                        title: 'No courses selected yet',
                        subtitle: 'Choose one or more courses above to configure the fee plan.',
                      ),
                    for (int i = 0; i < fees.length; i++) ...[
                      AppCard(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${fees[i]['courseName']} Fee Plan',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setLocal(() => fees.removeAt(i)),
                                  child: const Text('Remove'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    initialValue: '${fees[i]['courseFee']}',
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(labelText: 'Course Fee (₹)'),
                                    onChanged: (v) => fees[i]['courseFee'] = num.tryParse(v) ?? 0,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    initialValue: '${fees[i]['discount']}',
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(labelText: 'Discount (₹)'),
                                    onChanged: (v) => fees[i]['discount'] = num.tryParse(v) ?? 0,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    initialValue: '${fees[i]['downPayment']}',
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(labelText: 'Down Payment (₹)'),
                                    onChanged: (v) => fees[i]['downPayment'] = num.tryParse(v) ?? 0,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    initialValue: '${fees[i]['noOfInst']}',
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(labelText: 'No. of EMIs'),
                                    onChanged: (v) => fees[i]['noOfInst'] = int.tryParse(v) ?? 1,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
            }
          }

          return AppFormDialog(
            title: isEdit
                ? 'Edit Student'
                : (fromEnquiry != null ? 'Student Registration' : 'New Student Admission'),
            subtitle: isEdit
                ? '${existing['studentCode'] ?? ''} • Step $step of 4'
                : (fromEnquiry != null ? 'Converting from enquiry • Step $step of 4' : 'Step $step of 4'),
            icon: Icons.school_outlined,
            maxWidth: 560,
            topBanner: _AdmissionStepBar(
              currentStep: step,
              onSelect: goToStep,
            ),
            actions: [
              OutlinedButton(
                onPressed: () {
                  if (step > 1) {
                    goToStep(step - 1);
                  } else {
                    Navigator.pop(ctx);
                  }
                },
                child: Text(step > 1 ? '← Back' : 'Close'),
              ),
              if (step < 4)
                ElevatedButton(
                  onPressed: () => goToStep(step + 1),
                  child: const Text('Next →'),
                )
              else
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (form['name'].toString().trim().isEmpty) {
                            goToStep(2);
                            showToast(context, 'Enter Student Name', isError: true);
                            return;
                          }
                          if (form['mobile'].toString().trim().isEmpty) {
                            goToStep(3);
                            showToast(context, 'Enter Student Mobile', isError: true);
                            return;
                          }
                          setLocal(() => saving = true);
                          try {
                            if (isEdit) {
                              await ApiClient.instance.put('${Endpoints.students}/${existing['_id'] ?? existing['id']}', form);
                            } else {
                              await ApiClient.instance.post(Endpoints.students, form);
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              showToast(context, isEdit ? 'Student updated successfully' : 'Student saved successfully');
                              _load();
                            }
                          } catch (e) {
                            if (mounted) showToast(context, e.toString(), isError: true);
                          } finally {
                            if (ctx.mounted) setLocal(() => saving = false);
                          }
                        },
                  child: Text(saving ? 'Saving...' : 'Save Student'),
                ),
            ],
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: Offset(goingForward ? 0.06 : -0.06, 0),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: buildStepContent(),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalCount = _students.length;
    final runningCount = _students.where((s) => _studentStatusOf(s) == 'Running').length;
    final droppedCount = _students.where((s) => _studentStatusOf(s) == 'Dropped').length;
    final onlineCount = _students.where((s) => s['batchMode'] == 'Online').length;
    final offlineCount = totalCount - onlineCount;

    final filtered = _students.where((s) {
      if (_modeFilter != 'ALL' && (s['batchMode'] ?? 'Offline') != _modeFilter) return false;
      if (_statusFilter != 'ALL' && _studentStatusOf(s) != _statusFilter) return false;
      return true;
    }).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  StatusBadge(label: 'Total: $totalCount', variant: BadgeVariant.info),
                  const SizedBox(width: 6),
                  StatusBadge(label: 'Running: $runningCount', variant: BadgeVariant.success),
                  const SizedBox(width: 6),
                  StatusBadge(label: 'Dropped: $droppedCount', variant: BadgeVariant.danger),
                  const SizedBox(width: 6),
                  StatusBadge(label: 'Offline: $offlineCount', variant: BadgeVariant.neutral),
                  const SizedBox(width: 6),
                  StatusBadge(label: 'Online: $onlineCount', variant: BadgeVariant.info),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          ResponsiveSearchActionBar(
            leading: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in const ['ALL', 'Offline', 'Online']) ...[
                    ChoiceChip(
                      label: Text(m == 'ALL' ? 'All ($totalCount)' : m),
                      selected: _modeFilter == m,
                      onSelected: (_) => setState(() => _modeFilter = m),
                    ),
                    const SizedBox(width: 6),
                  ],
                  for (final st in const ['Running', 'Completed', 'Transfered', 'Dropped']) ...[
                    ChoiceChip(
                      label: Text(st),
                      selected: _statusFilter == st,
                      onSelected: (sel) => setState(() => _statusFilter = sel ? st : 'ALL'),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            searchHint: 'Search student...',
            onSearchChanged: (v) {
              _search = v;
              _load();
            },
            actions: [
              ElevatedButton.icon(
                onPressed: () => _openAdmissionWizard(),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('New Admission'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading(label: 'Loading students...')
                : filtered.isEmpty
                    ? Align(
                        alignment: Alignment.topCenter,
                        child: EmptyState(
                          icon: Icons.school_outlined,
                          title: 'No students found',
                          subtitle: 'Try adjusting your search or filters, or add a new admission.',
                          action: ElevatedButton.icon(
                            onPressed: () => _openAdmissionWizard(),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('New Admission'),
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final s = filtered[i];
                            final st = _studentStatusOf(s);
                            final cfs = (s['courseFees'] as List?) ?? [];
                            final courseNames = cfs
                                .map((cf) => cf is Map ? (cf['course']?['name'] ?? '') : '')
                                .where((e) => e.toString().isNotEmpty)
                                .join(', ');
                            final totalFee = cfs.fold<num>(
                              0,
                              (sum, cf) => sum + (num.tryParse((cf is Map ? (cf['actualFee'] ?? cf['courseFee']) : 0).toString()) ?? 0),
                            );
                            final totalPaid = cfs.fold<num>(
                              0,
                              (sum, cf) => sum + (num.tryParse((cf is Map ? cf['totalAmountPaid'] : 0).toString()) ?? 0),
                            );
                            final totalDue = cfs.fold<num>(
                              0,
                              (sum, cf) => sum + (num.tryParse((cf is Map ? cf['outstandingAmt'] : 0).toString()) ?? 0),
                            );
                            final feePct = totalFee > 0 ? (totalPaid / totalFee).clamp(0.0, 1.0) : 1.0;
                            final name = (s['name'] ?? '').toString();
                            return FadeSlideEntrance(
                              index: i,
                              child: AppCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        CircleAvatar(
                                          radius: 21,
                                          backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
                                          child: Text(
                                            name.isNotEmpty ? name[0].toUpperCase() : 'S',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: Theme.of(context).colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                                  StatusBadge(label: (s['studentCode'] ?? '').toString(), variant: BadgeVariant.info),
                                                  StatusBadge(
                                                    label: (s['batchMode'] ?? 'Offline').toString(),
                                                    variant: s['batchMode'] == 'Online' ? BadgeVariant.info : BadgeVariant.success,
                                                  ),
                                                  StatusBadge(label: st, variant: _statusVariant(st)),
                                                ],
                                              ),
                                              const SizedBox(height: 5),
                                              Text(
                                                'Mobile: ${s['mobile'] ?? '—'} · Course: ${courseNames.isEmpty ? '—' : courseNames} · Admitted: ${fmtDate(s['admissionDate'])}',
                                                style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor, height: 1.35),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (cfs.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'Fee ${fmtMoney(totalFee)} · Paid ${fmtMoney(totalPaid)} · ${totalDue <= 0 ? 'Cleared' : 'Due ${fmtMoney(totalDue)}'}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                fontFeatures: const [FontFeature.tabularFigures()],
                                                color: totalDue <= 0 ? AppColors.success : Theme.of(context).hintColor,
                                              ),
                                            ),
                                          ),
                                          StatusBadge(
                                            label: totalDue <= 0 ? 'Paid' : 'Due ${fmtMoney(totalDue)}',
                                            variant: totalDue <= 0 ? BadgeVariant.success : BadgeVariant.warning,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                          value: feePct,
                                          minHeight: 5,
                                          backgroundColor: Theme.of(context).dividerColor,
                                          color: totalDue <= 0 ? AppColors.success : Theme.of(context).colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        OutlinedButton(
                                          onPressed: () => _showFeeSchedule(s),
                                          child: const Text('Fee Schedule'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () => _openAdmissionWizard(existing: s),
                                          child: const Text('Edit'),
                                        ),
                                        PopupMenuButton<String>(
                                          onSelected: (next) => _updateStudentStatus(s, next),
                                          itemBuilder: (_) => [
                                            for (final opt in const ['Running', 'Completed', 'Transfered', 'Dropped'])
                                              PopupMenuItem(
                                                value: opt,
                                                child: Row(
                                                  children: [
                                                    if (st == opt) ...[
                                                      const Icon(Icons.check_rounded, size: 16),
                                                      const SizedBox(width: 6),
                                                    ],
                                                    Text(opt, style: const TextStyle(fontWeight: FontWeight.w600)),
                                                  ],
                                                ),
                                              ),
                                          ],
                                          child: IgnorePointer(
                                            child: OutlinedButton.icon(
                                              onPressed: () {},
                                              icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                                              label: Text(st),
                                            ),
                                          ),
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

/// Clean single-line animated step indicator that never wraps awkwardly onto 2 lines.
class _AdmissionStepBar extends StatelessWidget {
  final int currentStep;
  final ValueChanged<int> onSelect;

  const _AdmissionStepBar({
    required this.currentStep,
    required this.onSelect,
  });

  static const _steps = [
    (1, 'Course'),
    (2, 'Personal'),
    (3, 'Address'),
    (4, 'Fees'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final onPrimary = isDark ? const Color(0xFF061826) : Colors.white;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final muted = isDark ? AppColors.darkMuted : AppColors.lightMuted;

    return Row(
      children: [
        for (int i = 0; i < _steps.length; i++) ...[
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: () => onSelect(_steps[i].$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                decoration: BoxDecoration(
                  color: currentStep == _steps[i].$1
                      ? primary.withValues(alpha: isDark ? 0.2 : 0.12)
                      : (_steps[i].$1 < currentStep
                          ? AppColors.successSolid.withValues(alpha: isDark ? 0.16 : 0.08)
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: currentStep == _steps[i].$1
                        ? primary
                        : (_steps[i].$1 < currentStep ? AppColors.success.withValues(alpha: 0.45) : border),
                    width: currentStep == _steps[i].$1 ? 1.4 : 1,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: currentStep == _steps[i].$1
                            ? primary
                            : (_steps[i].$1 < currentStep
                                ? AppColors.success
                                : (isDark ? AppColors.darkRaised : AppColors.lightRaised)),
                      ),
                      alignment: Alignment.center,
                      child: _steps[i].$1 < currentStep
                          ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
                          : Text(
                              '${_steps[i].$1}',
                              style: TextStyle(
                                fontFamily: AppTheme.fontFamily,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: currentStep == _steps[i].$1 ? onPrimary : muted,
                              ),
                            ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _steps[i].$2,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          fontSize: 11,
                          fontWeight: currentStep == _steps[i].$1 ? FontWeight.w800 : FontWeight.w600,
                          color: currentStep == _steps[i].$1
                              ? (isDark ? AppColors.darkText : AppColors.lightText)
                              : muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (i < _steps.length - 1) const SizedBox(width: 5),
        ],
      ],
    );
  }
}
