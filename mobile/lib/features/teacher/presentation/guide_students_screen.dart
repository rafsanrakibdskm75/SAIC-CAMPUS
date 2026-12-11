import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../authentication/data/auth_repository.dart';
import '../../../core/widgets/saic_app_bar.dart';

class GuideStudentsScreen extends ConsumerStatefulWidget {
  const GuideStudentsScreen({super.key});

  @override
  ConsumerState<GuideStudentsScreen> createState() =>
      _GuideStudentsScreenState();
}

class _GuideStudentsScreenState extends ConsumerState<GuideStudentsScreen> {
  final _rollController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  AcademicCatalogDto? _catalog;
  List<Map<String, dynamic>> _preRegistered = const [];
  String? _branchId;
  String? _programId;
  String? _departmentId;
  String? _sessionId;
  String? _termId;
  String? _batchId;
  String? _sectionId;
  bool _createAccount = false;
  bool _busy = false;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rollController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final catalog = await ref
          .read(authRepositoryProvider)
          .fetchAcademicCatalog();
      final res = await ref
          .read(dioProvider)
          .get<Map<String, dynamic>>('/teachers/me/students/pre-registered');
      final raw =
          (res.data?['data']?['items'] as List<dynamic>?) ?? const <dynamic>[];
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _preRegistered = raw.cast<Map<String, dynamic>>();
        _branchId ??= catalog.branches.firstOrNull?.id;
        _programId ??= catalog.programs.firstOrNull?.id;
        _departmentId ??= catalog.departments.firstOrNull?.id;
        _sessionId ??= catalog.sessions.firstOrNull?.id;
        _termId ??= catalog.terms.firstOrNull?.id;
        _batchId ??= catalog.batches.firstOrNull?.id;
        _sectionId ??= catalog.sections.firstOrNull?.id;
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() => _feedback = classifyDioException(err).message);
    }
  }

  Future<void> _saveStudent() async {
    if (_rollController.text.trim().length < 2 ||
        _nameController.text.trim().length < 2 ||
        _programId == null ||
        _departmentId == null ||
        _sessionId == null ||
        _batchId == null ||
        _sectionId == null) {
      setState(() => _feedback = 'Please fill in Roll, Name, and cohort.');
      return;
    }
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/teachers/me/students/pre-register',
            data: <String, dynamic>{
              'studentIdNumber': _rollController.text.trim(),
              'fullName': _nameController.text.trim(),
              'phone': _phoneController.text.trim(),
              'programId': _programId,
              'departmentId': _departmentId,
              'sessionId': _sessionId,
              'batchId': _batchId,
              'sectionId': _sectionId,
              if (_branchId != null) 'branchId': _branchId,
              if (_termId != null) 'termId': _termId,
              'createAccount': _createAccount,
              if (_createAccount) 'email': _emailController.text.trim(),
              if (_createAccount) 'password': _passwordController.text,
            },
          );
      if (!mounted) return;
      _rollController.clear();
      _nameController.clear();
      _phoneController.clear();
      _emailController.clear();
      _passwordController.clear();
      setState(() {
        _busy = false;
        _feedback = _createAccount
            ? 'Student account created and verified!'
            : 'Student record saved for Roll auto-fill!';
      });
      await _load();
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _feedback = classifyDioException(err).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    return Scaffold(
      appBar: const SaicPageAppBar(title: Text('Guide Teacher: Students')),
      body: SaicLayeredBody(
        child: catalog == null
          ? Center(
              child: _feedback != null
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(_feedback!),
                    )
                  : const CircularProgressIndicator(),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Add Student Info / Create Account',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _rollController,
                          decoration: const InputDecoration(
                            labelText: 'College Student ID / Roll',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Full Name',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _departmentId,
                          decoration: const InputDecoration(
                            labelText: 'Department',
                            border: OutlineInputBorder(),
                          ),
                          items: catalog.departments
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d.id,
                                  child: Text(d.displayLabel),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _departmentId = v),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _sectionId,
                          decoration: const InputDecoration(
                            labelText: 'Section',
                            border: OutlineInputBorder(),
                          ),
                          items: catalog.sections
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s.id,
                                  child: Text(s.displayLabel),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _sectionId = v),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _createAccount,
                          onChanged: (v) =>
                              setState(() => _createAccount = v ?? false),
                          title: const Text(
                            'Also create verified student account now',
                          ),
                        ),
                        if (_createAccount) ...[
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Student Gmail / Email',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _passwordController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Initial Password (min 8 chars)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (_feedback != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(_feedback!),
                          ),
                        FilledButton(
                          onPressed: _busy ? null : _saveStudent,
                          child: Text(_busy ? 'Saving...' : 'Save Student'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Pre-Registered Students (${_preRegistered.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ..._preRegistered.map(
                  (p) => Card(
                    child: ListTile(
                      title: Text('${p['full_name']} (${p['student_id_number']})'),
                      subtitle: Text(
                        '${p['department_code']} · ${p['batch_code']}/${p['section_code']}',
                      ),
                      trailing: Text(
                        p['claimed_by_user_id'] != null ? 'Active' : 'Waiting',
                      ),
                    ),
                  ),
                ),
              ],
            )
      ),
    );
  }
}
