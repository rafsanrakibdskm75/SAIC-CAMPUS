import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../authentication/data/auth_repository.dart';

class EditProfileRequestScreen extends StatefulWidget {
  const EditProfileRequestScreen({super.key, required this.isTeacher});

  final bool isTeacher;

  @override
  State<EditProfileRequestScreen> createState() =>
      _EditProfileRequestScreenState();
}

class _EditProfileRequestScreenState extends State<EditProfileRequestScreen> {
  static const _bloodGroups = [
    '',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  final _formKey = GlobalKey<FormState>();

  final _fullNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  // Student controllers
  final _studentIdCtrl = TextEditingController();
  final _guardianPhoneCtrl = TextEditingController();

  // Teacher controllers
  final _designationCtrl = TextEditingController();
  final _qualificationCtrl = TextEditingController();
  final _employeeCodeCtrl = TextEditingController();

  String _bloodGroup = '';
  String? _programId;
  String? _departmentId;
  String? _sessionId;
  String? _batchId;
  String? _sectionId;
  String? _branchId;

  bool _loading = true;
  bool _submitting = false;
  String? _loadError;
  String? _submitError;

  AcademicCatalogDto? _catalog;
  Map<String, dynamic>? _pendingRequest;
  Map<String, dynamic>? _latestRequest;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _addressCtrl.dispose();
    _bioCtrl.dispose();
    _reasonCtrl.dispose();
    _studentIdCtrl.dispose();
    _guardianPhoneCtrl.dispose();
    _designationCtrl.dispose();
    _qualificationCtrl.dispose();
    _employeeCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final dio = context.read<Dio>();
      final authRepo = context.read<AuthRepository>();
      final results = await Future.wait<dynamic>([
        dio.get<Map<String, dynamic>>('/auth/me/profile-update-request'),
        authRepo.fetchAcademicCatalog(),
      ]);

      final res = results[0] as Response<Map<String, dynamic>>;
      final catalog = results[1] as AcademicCatalogDto;
      final data = res.data?['data'] as Map<String, dynamic>? ?? {};

      final current =
          (data['currentProfile'] as Map<String, dynamic>?) ?? const {};
      final pending = data['pendingRequest'] as Map<String, dynamic>?;
      final latest = data['latestRequest'] as Map<String, dynamic>?;
      final pendingChanges =
          (pending?['requestedChanges'] as Map<String, dynamic>?) ?? const {};

      String strVal(String key) {
        final raw = pendingChanges.containsKey(key)
            ? pendingChanges[key]
            : current[key];
        return raw == null ? '' : raw.toString();
      }

      String? nullableId(String key, List<AcademicNodeDto> list) {
        final raw = strVal(key).trim();
        if (raw.isEmpty) return null;
        return list.any((n) => n.id == raw) ? raw : null;
      }

      if (!mounted) return;
      _fullNameCtrl.text = strVal('fullName');
      _phoneCtrl.text = strVal('phone');
      _dobCtrl.text = strVal('dateOfBirth');
      _addressCtrl.text = strVal('address');
      _bioCtrl.text = strVal('bio');
      _reasonCtrl.text = (pending?['reason'] ?? '').toString();

      final bg = strVal('bloodGroup').toUpperCase();
      _bloodGroup = _bloodGroups.contains(bg) ? bg : '';

      if (widget.isTeacher) {
        _designationCtrl.text = strVal('designation');
        _qualificationCtrl.text = strVal('qualification');
        _employeeCodeCtrl.text = strVal('employeeCode');
        _departmentId = nullableId('departmentId', catalog.departments);
        _branchId = nullableId('branchId', catalog.branches);
      } else {
        _studentIdCtrl.text = strVal('studentIdNumber');
        _guardianPhoneCtrl.text = strVal('guardianPhone');
        _programId = nullableId('programId', catalog.programs);
        _departmentId = nullableId('departmentId', catalog.departments);
        _sessionId = nullableId('sessionId', catalog.sessions);
        _batchId = nullableId('batchId', catalog.batches);
        _sectionId = nullableId('sectionId', catalog.sections);
        _branchId = nullableId('branchId', catalog.branches);
      }

      setState(() {
        _catalog = catalog;
        _pendingRequest = pending;
        _latestRequest = latest;
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = SaicApiError.message(
          err,
          fallback: 'Unable to load editable profile details.',
        );
      });
    }
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    DateTime initial = DateTime(now.year - 18, 1, 1);
    final parsed = DateTime.tryParse(_dobCtrl.text.trim());
    if (parsed != null) initial = parsed;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1940),
      lastDate: now,
    );
    if (picked != null && mounted) {
      final y = picked.year.toString().padLeft(4, '0');
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      setState(() => _dobCtrl.text = '$y-$m-$d');
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });

    final payload = <String, dynamic>{
      'fullName': _fullNameCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
      'bloodGroup': _bloodGroup,
      'dateOfBirth': _dobCtrl.text.trim(),
      'address': _addressCtrl.text.trim(),
      'bio': _bioCtrl.text.trim(),
      'reason': _reasonCtrl.text.trim(),
    };

    if (widget.isTeacher) {
      payload.addAll({
        'designation': _designationCtrl.text.trim(),
        'qualification': _qualificationCtrl.text.trim(),
        'employeeCode': _employeeCodeCtrl.text.trim(),
        if (_departmentId != null) 'departmentId': _departmentId,
        'branchId': _branchId ?? '',
      });
    } else {
      payload.addAll({
        'studentIdNumber': _studentIdCtrl.text.trim(),
        'guardianPhone': _guardianPhoneCtrl.text.trim(),
        if (_programId != null) 'programId': _programId,
        if (_departmentId != null) 'departmentId': _departmentId,
        if (_sessionId != null) 'sessionId': _sessionId,
        if (_batchId != null) 'batchId': _batchId,
        if (_sectionId != null) 'sectionId': _sectionId,
        'branchId': _branchId ?? '',
      });
    }

    try {
      final dio = context.read<Dio>();
      final res = await dio.post<Map<String, dynamic>>(
        '/auth/me/profile-update-request',
        data: payload,
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      final msg =
          data?['message']?.toString() ??
          'Profile update submitted for admin approval.';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      Navigator.of(context).pop(true);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = SaicApiError.message(
          err,
          fallback: 'Could not submit profile update request.',
        );
      });
    }
  }

  Future<void> _cancelPending() async {
    final id = _pendingRequest?['id']?.toString();
    if (id == null || id.isEmpty) return;
    setState(() => _submitting = true);
    try {
      await context.read<Dio>().delete<Map<String, dynamic>>(
        '/auth/me/profile-update-request/$id',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pending profile request cancelled.')),
      );
      Navigator.of(context).pop(true);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = SaicApiError.message(
          err,
          fallback: 'Unable to cancel pending request.',
        );
      });
    }
  }

  List<AcademicNodeDto> _filteredDepartments() {
    final list = _catalog?.departments ?? const [];
    if (widget.isTeacher || _programId == null) return list;
    final filtered = list.where((d) => d.programId == _programId).toList();
    return filtered.isEmpty ? list : filtered;
  }

  List<AcademicNodeDto> _filteredSessions() {
    final list = _catalog?.sessions ?? const [];
    if (_programId == null) return list;
    final filtered = list.where((s) => s.programId == _programId).toList();
    return filtered.isEmpty ? list : filtered;
  }

  List<AcademicNodeDto> _filteredBatches() {
    final list = _catalog?.batches ?? const [];
    final filtered = list.where((b) {
      final deptOk = _departmentId == null || b.departmentId == _departmentId;
      final sessOk = _sessionId == null || b.sessionId == _sessionId;
      return deptOk && sessOk;
    }).toList();
    return filtered.isEmpty ? list : filtered;
  }

  List<AcademicNodeDto> _filteredSections() {
    final list = _catalog?.sections ?? const [];
    if (_batchId == null) return list;
    final filtered = list.where((s) => s.batchId == _batchId).toList();
    return filtered.isEmpty ? list : filtered;
  }

  Widget _buildNodeDropdown({
    required String label,
    required String? value,
    required List<AcademicNodeDto> items,
    required ValueChanged<String?> onChanged,
    bool allowEmpty = false,
  }) {
    final validValue = items.any((e) => e.id == value) ? value : null;
    return DropdownButtonFormField<String?>(
      initialValue: validValue,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        if (allowEmpty)
          const DropdownMenuItem<String?>(value: null, child: Text('Not Set')),
        ...items.map(
          (n) => DropdownMenuItem<String?>(
            value: n.id,
            child: Text(n.displayLabel, overflow: TextOverflow.ellipsis),
          ),
        ),
      ],
      onChanged: _submitting ? null : onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPending = _pendingRequest != null;
    final isLastRejected = !hasPending && _latestRequest?['status'] == 'REJECTED';

    return Scaffold(
      appBar: const SaicPageAppBar(title: Text('Edit Full Profile')),
      body: SaicLayeredBody(
        child: SafeArea(
          child: _loading
              ? const SaicLoadingView()
              : _loadError != null
              ? SaicErrorState(
                  message: _loadError!,
                  retryLabel: 'Retry',
                  onRetry: _loadData,
                )
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicSurfaceCard(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Text(
                                'Changes submitted here are sent to Admin for review. Your app profile will update automatically once approved.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (hasPending) ...[
                        const SizedBox(height: SaicSpacing.sm),
                        SaicSurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.hourglass_top_rounded,
                                    size: 18,
                                    color: scheme.tertiary,
                                  ),
                                  const SizedBox(width: SaicSpacing.xs),
                                  Expanded(
                                    child: Text(
                                      'Pending Admin Review',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _submitting
                                        ? null
                                        : _cancelPending,
                                    child: const Text('Cancel Request'),
                                  ),
                                ],
                              ),
                              Text(
                                'You can modify the form below to update your pending request before Admin reviews it.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ] else if (isLastRejected) ...[
                        const SizedBox(height: SaicSpacing.sm),
                        SaicSurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Previous Request Declined',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: scheme.error,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              if ((_latestRequest?['reviewNotes'] ?? '')
                                  .toString()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Admin note: ${_latestRequest!['reviewNotes']}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: SaicSpacing.md),

                      const SaicSectionHeader(title: 'Personal Information'),
                      const SizedBox(height: SaicSpacing.xs),
                      SaicSurfaceCard(
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _fullNameCtrl,
                              enabled: !_submitting,
                              decoration: const InputDecoration(
                                labelText: 'Full Name *',
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().length < 2)
                                  ? 'Enter your full name (min 2 characters)'
                                  : null,
                            ),
                            const SizedBox(height: SaicSpacing.sm),
                            TextFormField(
                              controller: _phoneCtrl,
                              enabled: !_submitting,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Phone Number',
                                hintText: '+88017XXXXXXXX',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: SaicSpacing.sm),
                            DropdownButtonFormField<String>(
                              initialValue: _bloodGroup,
                              decoration: const InputDecoration(
                                labelText: 'Blood Group',
                                border: OutlineInputBorder(),
                              ),
                              items: _bloodGroups
                                  .map(
                                    (bg) => DropdownMenuItem<String>(
                                      value: bg,
                                      child: Text(
                                        bg.isEmpty ? 'Not Set' : bg,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _submitting
                                  ? null
                                  : (v) =>
                                        setState(() => _bloodGroup = v ?? ''),
                            ),
                            const SizedBox(height: SaicSpacing.sm),
                            TextFormField(
                              controller: _dobCtrl,
                              readOnly: true,
                              enabled: !_submitting,
                              onTap: _pickDateOfBirth,
                              decoration: InputDecoration(
                                labelText: 'Date of Birth (YYYY-MM-DD)',
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  icon: const Icon(Icons.calendar_today_outlined),
                                  onPressed: _submitting
                                      ? null
                                      : _pickDateOfBirth,
                                ),
                              ),
                            ),
                            const SizedBox(height: SaicSpacing.sm),
                            TextFormField(
                              controller: _addressCtrl,
                              enabled: !_submitting,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                labelText: 'Address',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: SaicSpacing.sm),
                            TextFormField(
                              controller: _bioCtrl,
                              enabled: !_submitting,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                labelText: 'Short Bio',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.md),

                      SaicSectionHeader(
                        title: widget.isTeacher
                            ? 'Faculty & Official Information'
                            : 'Academic Information',
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      SaicSurfaceCard(
                        child: Column(
                          children: widget.isTeacher
                              ? [
                                  TextFormField(
                                    controller: _designationCtrl,
                                    enabled: !_submitting,
                                    decoration: const InputDecoration(
                                      labelText: 'Designation',
                                      hintText: 'e.g. Lecturer / Instructor',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  TextFormField(
                                    controller: _qualificationCtrl,
                                    enabled: !_submitting,
                                    decoration: const InputDecoration(
                                      labelText: 'Qualification',
                                      hintText: 'e.g. BSc in CSE',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  TextFormField(
                                    controller: _employeeCodeCtrl,
                                    enabled: !_submitting,
                                    decoration: const InputDecoration(
                                      labelText: 'Employee Code',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  _buildNodeDropdown(
                                    label: 'Department',
                                    value: _departmentId,
                                    items: _filteredDepartments(),
                                    onChanged: (v) =>
                                        setState(() => _departmentId = v),
                                  ),
                                  if ((_catalog?.branches ?? const [])
                                      .isNotEmpty) ...[
                                    const SizedBox(height: SaicSpacing.sm),
                                    _buildNodeDropdown(
                                      label: 'Campus / Branch',
                                      value: _branchId,
                                      items: _catalog!.branches,
                                      allowEmpty: true,
                                      onChanged: (v) =>
                                          setState(() => _branchId = v),
                                    ),
                                  ],
                                ]
                              : [
                                  TextFormField(
                                    controller: _studentIdCtrl,
                                    enabled: !_submitting,
                                    decoration: const InputDecoration(
                                      labelText: 'Student ID / BTEB Board Roll',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  TextFormField(
                                    controller: _guardianPhoneCtrl,
                                    enabled: !_submitting,
                                    keyboardType: TextInputType.phone,
                                    decoration: const InputDecoration(
                                      labelText: 'Guardian Phone',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  _buildNodeDropdown(
                                    label: 'Program',
                                    value: _programId,
                                    items: _catalog?.programs ?? const [],
                                    onChanged: (v) => setState(() {
                                      _programId = v;
                                      _departmentId = null;
                                      _sessionId = null;
                                      _batchId = null;
                                      _sectionId = null;
                                    }),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  _buildNodeDropdown(
                                    label: 'Department',
                                    value: _departmentId,
                                    items: _filteredDepartments(),
                                    onChanged: (v) => setState(() {
                                      _departmentId = v;
                                      _batchId = null;
                                      _sectionId = null;
                                    }),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  _buildNodeDropdown(
                                    label: 'Academic Session',
                                    value: _sessionId,
                                    items: _filteredSessions(),
                                    onChanged: (v) => setState(() {
                                      _sessionId = v;
                                      _batchId = null;
                                      _sectionId = null;
                                    }),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  _buildNodeDropdown(
                                    label: 'Batch',
                                    value: _batchId,
                                    items: _filteredBatches(),
                                    onChanged: (v) => setState(() {
                                      _batchId = v;
                                      _sectionId = null;
                                    }),
                                  ),
                                  const SizedBox(height: SaicSpacing.sm),
                                  _buildNodeDropdown(
                                    label: 'Section',
                                    value: _sectionId,
                                    items: _filteredSections(),
                                    onChanged: (v) =>
                                        setState(() => _sectionId = v),
                                  ),
                                  if ((_catalog?.branches ?? const [])
                                      .isNotEmpty) ...[
                                    const SizedBox(height: SaicSpacing.sm),
                                    _buildNodeDropdown(
                                      label: 'Campus / Branch',
                                      value: _branchId,
                                      items: _catalog!.branches,
                                      allowEmpty: true,
                                      onChanged: (v) =>
                                          setState(() => _branchId = v),
                                    ),
                                  ],
                                ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.md),

                      SaicSurfaceCard(
                        child: TextFormField(
                          controller: _reasonCtrl,
                          enabled: !_submitting,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Note for Admin (Optional)',
                            hintText:
                                'e.g. Correcting spelling or updated phone number',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),

                      if (_submitError != null) ...[
                        const SizedBox(height: SaicSpacing.sm),
                        Text(
                          _submitError!,
                          style: TextStyle(color: scheme.error),
                        ),
                      ],

                      const SizedBox(height: SaicSpacing.md),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_outlined),
                        label: Text(
                          hasPending
                              ? 'Update Pending Request'
                              : 'Submit for Admin Approval',
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.lg),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
