import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/password_strength_indicator.dart';
import '../data/auth_repository.dart';
import '../../../core/widgets/saic_app_bar.dart';

class TeacherRegistrationScreen extends ConsumerStatefulWidget {
  const TeacherRegistrationScreen({super.key});

  @override
  ConsumerState<TeacherRegistrationScreen> createState() =>
      _TeacherRegistrationScreenState();
}

class _TeacherRegistrationScreenState
    extends ConsumerState<TeacherRegistrationScreen> {
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _employeeCodeController = TextEditingController();
  final _qualificationController = TextEditingController();
  final _passwordController = TextEditingController();

  AcademicCatalogDto? _catalog;
  String? _branchId;
  String? _departmentId;
  String _designation = 'Lecturer';
  bool _submitting = false;
  String? _error;
  String? _assignedTeacherId;

  static const _designations = [
    'Lecturer',
    'Senior Lecturer',
    'Instructor',
    'Chief Instructor',
    'Assistant Professor',
    'Department Head',
  ];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _employeeCodeController.dispose();
    _qualificationController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await ref
          .read(authRepositoryProvider)
          .fetchAcademicCatalog();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _branchId = catalog.branches.firstOrNull?.id;
        _departmentId = catalog.departments.firstOrNull?.id;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _submit() async {
    if (_departmentId == null ||
        _fullNameController.text.trim().length < 2 ||
        _emailController.text.trim().isEmpty ||
        _passwordController.text.length < 8) {
      setState(() {
        _error =
            'Please enter your full name, valid email, department, and a password (at least 8 characters).';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/auth/register/teacher',
        data: <String, dynamic>{
          'fullName': _fullNameController.text.trim(),
          'email': _emailController.text.trim(),
          'phone': _phoneController.text.trim(),
          'password': _passwordController.text,
          'departmentId': _departmentId,
          if (_branchId != null) 'branchId': _branchId,
          'designation': _designation,
          'qualification': _qualificationController.text.trim(),
          'employeeCode': _employeeCodeController.text.trim(),
        },
      );
      if (!mounted) return;
      final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
      setState(() {
        _assignedTeacherId = (data['employeeCode'] as String?) ?? 'Assigned';
        _submitting = false;
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _error = classifyDioException(err).message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    return Scaffold(
      appBar: SaicPageAppBar(
        title: const Text('Teacher Registration'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: _assignedTeacherId != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Registration received',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Thanks for registering as a teacher at Saic Institute of Management and Technology (SIMT). Your account is waiting for admin confirmation, and we will email you once it is active.',
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Unique Teacher ID: $_assignedTeacherId',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.go('/login'),
                      child: const Text('Back to Sign In'),
                    ),
                  ],
                )
              : catalog == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      initialValue: catalog.institutionName,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'College / Institution',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (catalog.branches.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        initialValue: _branchId,
                        decoration: const InputDecoration(
                          labelText: 'Campus Branch',
                          border: OutlineInputBorder(),
                        ),
                        items: catalog.branches
                            .map(
                              (b) => DropdownMenuItem(
                                value: b.id,
                                child: Text(b.name),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _branchId = v),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: _fullNameController,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _employeeCodeController,
                      decoration: const InputDecoration(
                        labelText: 'Unique Teacher ID (optional)',
                        hintText: 'Auto-generated if left blank',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number (optional)',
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
                      initialValue: _designation,
                      decoration: const InputDecoration(
                        labelText: 'Designation',
                        border: OutlineInputBorder(),
                      ),
                      items: _designations
                          .map(
                            (d) => DropdownMenuItem(value: d, child: Text(d)),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _designation = v ?? 'Lecturer'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _qualificationController,
                      decoration: const InputDecoration(
                        labelText: 'Qualification (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password (at least 8 characters)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    PasswordStrengthIndicator(controller: _passwordController),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child: Text(
                        _submitting
                            ? 'Submitting...'
                            : 'Submit Teacher Registration',
                      ),
                    ),
                  ],
                ),
        ),
      )
      ),
    );
  }
}
