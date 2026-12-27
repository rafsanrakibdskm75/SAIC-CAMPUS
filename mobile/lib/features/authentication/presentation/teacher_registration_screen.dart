import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/password_strength_indicator.dart';
import '../data/auth_repository.dart';
import 'auth_form_widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../core/widgets/saic_app_bar.dart';

class TeacherRegistrationScreen extends StatefulWidget {
  const TeacherRegistrationScreen({super.key});

  @override
  State<TeacherRegistrationScreen> createState() =>
      _TeacherRegistrationScreenState();
}

class _TeacherRegistrationScreenState extends State<TeacherRegistrationScreen> {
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
      final catalog = await context
          .read<AuthRepository>()
          .fetchAcademicCatalog();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _branchId = catalog.branches.firstOrNull?.id;
        _departmentId = catalog.departments.firstOrNull?.id;
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = SaicApiError.message(
          e,
          fallback: 'Unable to load academic catalog.',
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (_departmentId == null ||
        _fullNameController.text.trim().length < 2 ||
        _emailController.text.trim().isEmpty ||
        _passwordController.text.length < 8) {
      setState(() {
        _error = 'Please enter your full name, valid email, department, and a password (at least 8 characters).';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final dio = context.read<Dio>();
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
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() => _error = classifyDioException(err).message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Teacher registration failed. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.authTeacherRegistration),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: SaicLayeredBody(
        child: AuthFormLayout(
          child: _assignedTeacherId != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SaicSurfaceCard(
                      padding: const EdgeInsets.all(SaicSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const SaicIconBadge(
                                icon: Icons.check_circle_outline_rounded,
                                tone: SaicTone.success,
                              ),
                              const SizedBox(width: SaicSpacing.sm),
                              Expanded(
                                child: Text(
                                  l10n.authTeacherReceived,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(l10n.authTeacherReview),
                          const SizedBox(height: 12),
                          SaicStatusChip(
                            icon: Icons.badge_outlined,
                            tone: SaicTone.info,
                            label:
                                '${l10n.authAssignedTeacherId}: $_assignedTeacherId',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.go('/login'),
                      child: Text(l10n.authBackToSignIn),
                    ),
                  ],
                )
              : catalog == null
              ? _error != null
                    ? SaicErrorState(
                        message: _error!,
                        retryLabel: l10n.retryButton,
                        onRetry: () {
                          setState(() => _error = null);
                          _loadCatalog();
                        },
                      )
                    : const SaicLoadingView()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicSectionHeader(title: l10n.authPersonalDetails),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: catalog.institutionName,
                            readOnly: true,
                            decoration: InputDecoration(
                              labelText: l10n.authInstitution,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (catalog.branches.isNotEmpty) ...[
                            DropdownButtonFormField<String>(
                              initialValue: _branchId,
                              decoration: InputDecoration(
                                labelText: l10n.authCampusBranch,
                                border: const OutlineInputBorder(),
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
                            decoration: InputDecoration(
                              labelText: l10n.fullNameLabel,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _employeeCodeController,
                            decoration: InputDecoration(
                              labelText: l10n.authTeacherId,
                              hintText: l10n.authTeacherIdHint,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: l10n.emailLabel,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: l10n.authOptionalPhone,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicSectionHeader(title: l10n.authAcademicDetails),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _departmentId,
                            decoration: InputDecoration(
                              labelText: l10n.departmentLabel,
                              border: const OutlineInputBorder(),
                            ),
                            items: catalog.departments
                                .map(
                                  (d) => DropdownMenuItem(
                                    value: d.id,
                                    child: Text(d.displayLabel),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _departmentId = v),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            initialValue: _designation,
                            decoration: InputDecoration(
                              labelText: l10n.authDesignation,
                              border: const OutlineInputBorder(),
                            ),
                            items: _designations
                                .map(
                                  (d) => DropdownMenuItem(
                                    value: d,
                                    child: Text(d),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _designation = v ?? 'Lecturer'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _qualificationController,
                            decoration: InputDecoration(
                              labelText: l10n.authQualification,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicSectionHeader(title: l10n.authAccountDetails),
                          const SizedBox(height: 12),
                          AuthPasswordField(
                            controller: _passwordController,
                            label: l10n.passwordLabel,
                            hint: l10n.authPasswordHint,
                          ),
                          PasswordStrengthIndicator(
                            controller: _passwordController,
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      SaicInlineFeedback(
                        message: _error!,
                        tone: SaicTone.danger,
                      ),
                    ],
                    const SizedBox(height: 16),
                    AuthSubmitButton(
                      busy: _submitting,
                      onPressed: _submit,
                      label: l10n.authTeacherSubmit,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
