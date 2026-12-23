import 'package:flutter/material.dart';
import '../../config/endpoints.dart';
import '../../services/api_client.dart';
import '../../services/india_locations.dart';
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
        _students = ((sRes is Map ? sRes['data'] : sRes) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _courses = ((lk is Map ? lk['courses'] : []) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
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

  Future<void> _openAdmissionWizard({Map<String, dynamic>? fromEnquiry}) async {
    int step = 1;
    final form = <String, dynamic>{
      'issueDate': toInputDate(),
      'admissionDate': toInputDate(),
      'batchMode': (fromEnquiry?['batchMode'] ?? 'Offline').toString(),
      'cccRegNo': '',
      'oLevelRegNo': '',
      'examMonth': '',
      'examYear': '',
      'examCentre': '',
      'name': (fromEnquiry?['name'] ?? '').toString(),
      'dob': '',
      'gender': 'Male',
      'category': 'General',
      'qualification': '12th',
      'passingYear': '',
      'fatherName': (fromEnquiry?['fatherName'] ?? '').toString(),
      'occupation': 'Student',
      'motherName': '',
      'monthlyIncome': '',
      'addressLine1': (fromEnquiry?['address'] ?? '').toString(),
      'addressLine2': '',
      'state': 'Uttar Pradesh',
      'district': '',
      'city': '',
      'pinCode': '',
      'mobile': (fromEnquiry?['mobile'] ?? '').toString(),
      'homePhone': '',
      'otherContact': '',
      'email': (fromEnquiry?['email'] ?? '').toString(),
      'nielitEmail': '',
      'nielitPassword': '',
      'portalPassword': '',
      'enquiry': fromEnquiry?['_id'] ?? fromEnquiry?['id'],
      'courseFees': ((fromEnquiry?['courses'] as List?) ?? []).map(_buildFeeEntry).toList(),
    };

    List<String> states = List.of(IndiaLocations.fallbackStates);
    List<String> districts = [];
    List<String> cities = [];
    bool pinBusy = false;
    bool saving = false;

    final statesFuture = IndiaLocations.fetchStates();
    final initDistFuture = IndiaLocations.fetchDistricts(form['state'].toString());
    final initCityFuture = IndiaLocations.fetchCities(form['state'].toString());

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          statesFuture.then((s) {
            if (states.length == IndiaLocations.fallbackStates.length && s.isNotEmpty) {
              setLocal(() => states = s);
            }
          });
          initDistFuture.then((d) {
            if (districts.isEmpty && d.isNotEmpty) setLocal(() => districts = d);
          });
          initCityFuture.then((c) {
            if (cities.isEmpty && c.isNotEmpty) setLocal(() => cities = c);
          });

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

          return AlertDialog(
            title: Text(fromEnquiry != null ? 'Student Registration (From Enquiry)' : 'New Student Admission'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 4-Step Indicator
                    Row(
                      children: [
                        for (final entry in const [
                          (1, 'Course'),
                          (2, 'Personal'),
                          (3, 'Address'),
                          (4, 'Fees'),
                        ])
                          Expanded(
                            child: InkWell(
                              onTap: () => setLocal(() => step = entry.$1),
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: step == entry.$1
                                      ? Theme.of(ctx).colorScheme.primary.withOpacity(0.14)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: step == entry.$1
                                        ? Theme.of(ctx).colorScheme.primary
                                        : Theme.of(ctx).dividerColor,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${entry.$1}. ${entry.$2}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: step == entry.$1 ? FontWeight.w800 : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (step == 1) ...[
                      Row(
                        children: [
                          Expanded(child: DateInputField(label: 'Form Issue Date', required: true, value: form['issueDate'].toString(), onChanged: (v) => setLocal(() => form['issueDate'] = v))),
                          const SizedBox(width: 10),
                          Expanded(child: DateInputField(label: 'Admission Date', required: true, value: form['admissionDate'].toString(), onChanged: (v) => setLocal(() => form['admissionDate'] = v))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: form['batchMode'].toString(),
                        decoration: const InputDecoration(labelText: 'Batch Mode *'),
                        items: const [
                          DropdownMenuItem(value: 'Offline', child: Text('Offline Batch')),
                          DropdownMenuItem(value: 'Online', child: Text('Online Batch')),
                        ],
                        onChanged: (v) => setLocal(() => form['batchMode'] = v ?? 'Offline'),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['cccRegNo'].toString(), decoration: const InputDecoration(labelText: 'CCC Reg. No'), onChanged: (v) => form['cccRegNo'] = v),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['oLevelRegNo'].toString(), decoration: const InputDecoration(labelText: 'O Level Reg. No'), onChanged: (v) => form['oLevelRegNo'] = v),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['examCentre'].toString(), decoration: const InputDecoration(labelText: 'Exam Centre'), onChanged: (v) => form['examCentre'] = v),
                    ],

                    if (step == 2) ...[
                      TextFormField(initialValue: form['name'].toString(), decoration: const InputDecoration(labelText: 'Student Name *'), onChanged: (v) => form['name'] = v),
                      const SizedBox(height: 10),
                      DateInputField(label: 'Date of Birth', value: form['dob'].toString(), onChanged: (v) => setLocal(() => form['dob'] = v)),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: form['gender'].toString(),
                        decoration: const InputDecoration(labelText: 'Gender'),
                        items: const ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                        onChanged: (v) => setLocal(() => form['gender'] = v ?? 'Male'),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: form['category'].toString(),
                        decoration: const InputDecoration(labelText: 'Category'),
                        items: const ['General', 'OBC', 'SC', 'ST', 'EWS'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (v) => setLocal(() => form['category'] = v ?? 'General'),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['fatherName'].toString(), decoration: const InputDecoration(labelText: 'Father Name'), onChanged: (v) => form['fatherName'] = v),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['motherName'].toString(), decoration: const InputDecoration(labelText: 'Mother Name'), onChanged: (v) => form['motherName'] = v),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['qualification'].toString(), decoration: const InputDecoration(labelText: 'Qualification'), onChanged: (v) => form['qualification'] = v),
                    ],

                    if (step == 3) ...[
                      TextFormField(initialValue: form['addressLine1'].toString(), decoration: const InputDecoration(labelText: 'Address Line 1'), onChanged: (v) => form['addressLine1'] = v),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['addressLine2'].toString(), decoration: const InputDecoration(labelText: 'Address Line 2'), onChanged: (v) => form['addressLine2'] = v),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: form['pinCode'].toString(),
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: pinBusy ? 'Pin Code (Checking...)' : 'Pin Code (6-digit auto-fill)'),
                        onChanged: onPinChanged,
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: states.contains(form['state']) ? form['state'].toString() : null,
                        decoration: const InputDecoration(labelText: 'State'),
                        items: states.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                        onChanged: (v) {
                          if (v != null) onStateChanged(v);
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: districts.contains(form['district']) ? form['district'].toString() : null,
                        decoration: const InputDecoration(labelText: 'District'),
                        items: districts.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                        onChanged: (v) => setLocal(() => form['district'] = v ?? ''),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: cities.contains(form['city']) ? form['city'].toString() : null,
                        decoration: const InputDecoration(labelText: 'City'),
                        items: cities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (v) => setLocal(() => form['city'] = v ?? ''),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['mobile'].toString(), keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile (Student) *'), onChanged: (v) => form['mobile'] = v),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['email'].toString(), keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email'), onChanged: (v) => form['email'] = v),
                      const SizedBox(height: 10),
                      TextFormField(initialValue: form['portalPassword'].toString(), decoration: const InputDecoration(labelText: 'Portal Password (Optional)'), onChanged: (v) => form['portalPassword'] = v),
                    ],

                    if (step == 4) ...[
                      DropdownButtonFormField<String>(
                        value: null,
                        decoration: InputDecoration(
                          labelText: fees.isEmpty ? 'Select a course...' : '+ Add another course...',
                        ),
                        items: _courses
                            .map((c) => DropdownMenuItem(
                                  value: c['_id'].toString(),
                                  child: Text('${c['name']} (${fmtMoney(c['actualFee'] ?? c['fee'] ?? 0)})'),
                                ))
                            .toList(),
                        onChanged: (cid) {
                          if (cid == null) return;
                          if (fees.any((f) => f['course'].toString() == cid)) return;
                          setLocal(() => fees.add(_buildFeeEntry(cid)));
                        },
                      ),
                      const SizedBox(height: 12),
                      for (int i = 0; i < fees.length; i++) ...[
                        AppCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('${fees[i]['courseName']} Fee Plan', style: const TextStyle(fontWeight: FontWeight.w800)),
                                  TextButton(
                                    onPressed: () => setLocal(() => fees.removeAt(i)),
                                    child: const Text('Remove'),
                                  ),
                                ],
                              ),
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
                              const SizedBox(height: 8),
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
                  ],
                ),
              ),
            ),
            actions: [
              OutlinedButton(
                onPressed: () {
                  if (step > 1) {
                    setLocal(() => step -= 1);
                  } else {
                    Navigator.pop(ctx);
                  }
                },
                child: Text(step > 1 ? '← Back' : 'Close'),
              ),
              Text('Step $step of 4', style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor)),
              if (step < 4)
                ElevatedButton(onPressed: () => setLocal(() => step += 1), child: const Text('Next →'))
              else
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (form['name'].toString().trim().isEmpty) {
                            setLocal(() => step = 2);
                            showToast(context, 'Enter Student Name', isError: true);
                            return;
                          }
                          if (form['mobile'].toString().trim().isEmpty) {
                            setLocal(() => step = 3);
                            showToast(context, 'Enter Student Mobile', isError: true);
                            return;
                          }
                          setLocal(() => saving = true);
                          try {
                            await ApiClient.instance.post(Endpoints.students, form);
                            Navigator.pop(ctx);
                            showToast(context, 'Student saved successfully');
                            _load();
                          } catch (e) {
                            showToast(context, e.toString(), isError: true);
                          } finally {
                            setLocal(() => saving = false);
                          }
                        },
                  child: Text(saving ? 'Saving...' : 'Save Student'),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _students.where((s) {
      if (_modeFilter != 'ALL' && (s['batchMode'] ?? 'Offline') != _modeFilter) return false;
      return true;
    }).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 10,
            children: [
              Wrap(
                spacing: 6,
                children: [
                  for (final m in const ['ALL', 'Offline', 'Online'])
                    ChoiceChip(
                      label: Text(m == 'ALL' ? 'All (${_students.length})' : m),
                      selected: _modeFilter == m,
                      onSelected: (_) => setState(() => _modeFilter = m),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 210,
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search student...',
                        prefixIcon: Icon(Icons.search, size: 18),
                        isDense: true,
                      ),
                      onChanged: (v) {
                        _search = v;
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _openAdmissionWizard(),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('New Admission'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const AppLoading()
                : filtered.isEmpty
                    ? const EmptyState(icon: Icons.school_outlined, title: 'No students found')
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final s = filtered[i];
                            final cfs = (s['courseFees'] as List?) ?? [];
                            final courseNames = cfs
                                .map((cf) => cf is Map ? (cf['course']?['name'] ?? '') : '')
                                .where((e) => e.toString().isNotEmpty)
                                .join(', ');
                            final totalDue = cfs.fold<num>(
                              0,
                              (sum, cf) => sum + (num.tryParse((cf is Map ? cf['outstandingAmt'] : 0).toString()) ?? 0),
                            );
                            return AppCard(
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 22,
                                    child: Text(
                                      (s['name'] ?? 'S').toString().isNotEmpty ? (s['name']).toString()[0].toUpperCase() : 'S',
                                      style: const TextStyle(fontWeight: FontWeight.w800),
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
                                            Text((s['name'] ?? '').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                            StatusBadge(label: (s['studentCode'] ?? '').toString(), variant: BadgeVariant.info),
                                            StatusBadge(
                                              label: (s['batchMode'] ?? 'Offline').toString(),
                                              variant: s['batchMode'] == 'Online' ? BadgeVariant.info : BadgeVariant.success,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Mobile: ${s['mobile'] ?? '—'} · Course: ${courseNames.isEmpty ? '—' : courseNames} · Admitted: ${fmtDate(s['admissionDate'])}',
                                          style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                        ),
                                      ],
                                    ),
                                  ),
                                  StatusBadge(
                                    label: totalDue <= 0 ? 'Paid' : 'Due ${fmtMoney(totalDue)}',
                                    variant: totalDue <= 0 ? BadgeVariant.success : BadgeVariant.warning,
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

