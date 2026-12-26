import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/password_strength_indicator.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_brand_logo.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_bloc.dart';
import '../data/auth_repository.dart';
import 'auth_form_widgets.dart';
import 'college_id_picker.dart';

class StudentRegistrationScreen extends StatefulWidget {
  const StudentRegistrationScreen({super.key});

  static const String fixedInstitutionName =
      'Saic Institute of Management & Technology';

  static const List<String> allowedSessions = <String>[
    '22-23',
    '23-24',
    '24-25',
    '25-26',
    '26-27',
  ];

  static const List<String> bloodGroups = <String>[
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  @override
  State<StudentRegistrationScreen> createState() =>
      _StudentRegistrationScreenState();
}

class _StudentRegistrationScreenState extends State<StudentRegistrationScreen> {
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _passwordController = TextEditingController();

  AcademicCatalogDto? _catalog;
  String? _loadError;
  String? _programId;
  String? _departmentId;
  String _selectedSessionCode = '25-26';
  String? _termId;
  String? _branchId;
  String? _bloodGroup;
  PickedCollegeIdFile? _collegeIdFile;
  PickedCollegeIdFile? _studentPhotoFile;
  String? _validationError;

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
    _studentIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Cleans redundant prefix repetition (e.g. `DIPLOMA — Diploma in Engineering`
  /// -> `Diploma in Engineering`) while keeping distinct codes readable.
  String _cleanLabel(AcademicNodeDto node) {
    final name = node.name.trim();
    final code = (node.code ?? '').trim();
    if (name.isEmpty) return code;
    if (code.isEmpty) return name;
    final lowerName = name.toLowerCase();
    final lowerCode = code.toLowerCase();
    if (lowerName.contains(lowerCode) || lowerCode.contains(lowerName)) {
      return name;
    }
    // Keep short department acronyms in parentheses: "Computer Science & Technology (CST)"
    if (code.length <= 6 && !code.contains('-')) {
      return '$name ($code)';
    }
    return name;
  }

  /// Deduplicates catalog options by normalized display label so repeated
  /// database entries never clutter the dropdown.
  List<AcademicNodeDto> _dedupeNodes(Iterable<AcademicNodeDto> nodes) {
    final seen = <String>{};
    final result = <AcademicNodeDto>[];
    for (final node in nodes) {
      final key = _cleanLabel(node).toLowerCase();
      if (key.isEmpty || seen.add(key)) {
        result.add(node);
      }
    }
    return result;
  }

  /// Resolves the catalog session node matching a short session code like `23-24`.
  AcademicNodeDto? _matchCatalogSession(
    AcademicCatalogDto catalog,
    String sessionCode,
  ) {
    final parts = sessionCode.split('-');
    final longCode = parts.length == 2
        ? '20${parts[0]}-${parts[1]}'
        : sessionCode;
    final fullCode = parts.length == 2
        ? '20${parts[0]}-20${parts[1]}'
        : sessionCode;
    for (final s in catalog.sessions) {
      final c = (s.code ?? '').trim().toLowerCase();
      final n = s.name.trim().toLowerCase();
      if (c == sessionCode ||
          c == longCode ||
          c == fullCode ||
          n.contains(sessionCode) ||
          n.contains(longCode)) {
        return s;
      }
    }
    return null;
  }

  List<AcademicNodeDto> _termsForSession(
    AcademicCatalogDto catalog,
    String sessionCode,
  ) {
    final matchedSession = _matchCatalogSession(catalog, sessionCode);
    final scoped = matchedSession == null
        ? catalog.terms
        : catalog.terms.where((t) => t.sessionId == matchedSession.id).toList();
    return _dedupeNodes(scoped.isNotEmpty ? scoped : catalog.terms);
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await context
          .read<AuthRepository>()
          .fetchAcademicCatalog();
      if (!mounted) return;
      final programs = _dedupeNodes(catalog.programs);
      final firstProg = programs.firstOrNull?.id;
      final depts = _dedupeNodes(
        catalog.departments.where(
          (d) => firstProg == null || d.programId == firstProg,
        ),
      );
      final firstDept =
          (depts.firstOrNull ?? _dedupeNodes(catalog.departments).firstOrNull)
              ?.id;
      final terms = _termsForSession(catalog, _selectedSessionCode);

      setState(() {
        _catalog = catalog;
        _branchId = catalog.branches.firstOrNull?.id;
        _programId = firstProg;
        _departmentId = firstDept;
        _termId = terms.firstOrNull?.id;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = SaicApiError.message(
          error,
          fallback: 'Unable to load academic catalog.',
        );
      });
    }
  }

  Widget _buildNodeSelector({
    required String label,
    required String? value,
    required List<AcademicNodeDto> items,
    required ValueChanged<String?> onChanged,
  }) {
    final effectiveValue = items.any((item) => item.id == value) ? value : null;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: effectiveValue,
          items: items
              .map(
                (item) => DropdownMenuItem<String>(
                  value: item.id,
                  child: Text(
                    _cleanLabel(item),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildStringSelector({
    required String label,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    String? emptyLabel,
  }) {
    final effectiveValue = items.contains(value) ? value : null;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: effectiveValue,
          hint: emptyLabel != null ? Text(emptyLabel) : null,
          items: items
              .map(
                (item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(item, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Future<void> _attachCollegeId() async {
    final picker = context.read<CollegeIdPickerFn>();
    try {
      final file = await picker();
      if (!mounted) return;
      if (file != null) {
        setState(() {
          _collegeIdFile = file;
          _validationError = null;
        });
      }
    } on CollegeIdPickerException catch (error) {
      if (!mounted) return;
      setState(() => _validationError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _validationError =
            'Unable to attach College ID image. Please try again.',
      );
    }
  }

  Future<void> _pickStudentPhoto() async {
    final picker = context.read<CollegeIdPickerFn>();
    try {
      final file = await picker();
      if (!mounted) return;
      if (file != null) {
        setState(() {
          _studentPhotoFile = file;
          _validationError = null;
        });
      }
    } on CollegeIdPickerException catch (error) {
      if (!mounted) return;
      setState(() => _validationError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _validationError =
            'Unable to select student photo. Please try again.',
      );
    }
  }

  Future<void> _submit() async {
    final catalog = _catalog;
    final fullName = _fullNameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final studentId = _studentIdController.text.trim();
    final password = _passwordController.text;
    final file = _collegeIdFile;

    if (fullName.length < 2) {
      setState(() => _validationError = 'Please enter your full name.');
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _validationError = 'Please enter a valid email address.');
      return;
    }
    if (studentId.length < 2) {
      setState(
        () => _validationError = 'Please enter your Student ID / Roll number.',
      );
      return;
    }
    if (password.length < 8 ||
        !RegExp(r'[A-Za-z]').hasMatch(password) ||
        !RegExp(r'\d').hasMatch(password)) {
      setState(
        () => _validationError = 'Password must be at least 8 characters and include a letter and a number.',
      );
      return;
    }
    if (_programId == null || _departmentId == null || file == null) {
      setState(
        () => _validationError = 'Please complete all academic selections and attach your College ID image.',
      );
      return;
    }

    final matchedSession = catalog != null
        ? _matchCatalogSession(catalog, _selectedSessionCode)
        : null;

    setState(() => _validationError = null);

    await context.read<AuthBloc>().registerStudent(
      StudentRegistrationInput(
        fullName: fullName,
        email: email,
        phone: phone,
        password: password,
        studentIdNumber: studentId,
        programId: _programId!,
        departmentId: _departmentId!,
        sessionId: matchedSession?.id ?? '',
        sessionCode: _selectedSessionCode,
        termId: _termId,
        branchId: _branchId,
        bloodGroup: _bloodGroup,
        collegeIdBytes: file.bytes,
        collegeIdFilename: file.filename,
        avatarBytes: _studentPhotoFile?.bytes,
        avatarFilename: _studentPhotoFile?.filename,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = context.watch<AuthBloc>().state;
    final scheme = Theme.of(context).colorScheme;
    final catalog = _catalog;

    final programs = catalog != null
        ? _dedupeNodes(catalog.programs)
        : const <AcademicNodeDto>[];
    final departments = catalog != null
        ? _dedupeNodes(
            catalog.departments.where(
              (d) => _programId == null || d.programId == _programId,
            ),
          )
        : const <AcademicNodeDto>[];
    final terms = catalog != null
        ? _termsForSession(catalog, _selectedSessionCode)
        : const <AcademicNodeDto>[];

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.registrationTitle),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: SaicLayeredBody(
        child: AuthFormLayout(
          child: catalog == null
              ? _loadError != null
                    ? SaicErrorState(
                        message: _loadError!,
                        retryLabel: l10n.retryButton,
                        onRetry: () {
                          setState(() => _loadError = null);
                          _loadCatalog();
                        },
                      )
                    : const SaicLoadingView()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Fixed Institution Header Card (no branch selector)
                    SaicSurfaceCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const SaicBrandLogo(size: 44, borderRadius: 12),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  StudentRegistrationScreen
                                      .fixedInstitutionName,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Official Student Registration',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Section 1: Personal Details
                    SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicSectionHeader(title: l10n.authPersonalDetails),
                          const SizedBox(height: SaicSpacing.sm),
                          TextField(
                            controller: _fullNameController,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: l10n.fullNameLabel,
                              prefixIcon: const Icon(Icons.person_outline),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: l10n.emailLabel,
                              prefixIcon: const Icon(Icons.email_outlined),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: l10n.phoneLabel,
                              prefixIcon: const Icon(Icons.phone_outlined),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _studentIdController,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: l10n.studentIdLabel,
                              prefixIcon: const Icon(Icons.badge_outlined),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _buildStringSelector(
                            label: 'Blood Group (for Digital ID Card)',
                            value: _bloodGroup,
                            items: StudentRegistrationScreen.bloodGroups,
                            emptyLabel: 'Select blood group (optional)',
                            onChanged: (next) =>
                                setState(() => _bloodGroup = next),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Section 2: Account Security
                    SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicSectionHeader(title: l10n.authAccountDetails),
                          const SizedBox(height: SaicSpacing.sm),
                          AuthPasswordField(
                            controller: _passwordController,
                            label: l10n.passwordLabel,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Minimum 8 characters with at least 1 letter and 1 number. You can sign in later with Email, Phone, or Student ID.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          PasswordStrengthIndicator(
                            controller: _passwordController,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Section 3: Academic Details (No Batch / No Section)
                    SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicSectionHeader(title: l10n.authAcademicDetails),
                          const SizedBox(height: SaicSpacing.sm),
                          _buildNodeSelector(
                            label: l10n.programLabel,
                            value: _programId,
                            items: programs,
                            onChanged: (next) {
                              final nextDepts = _dedupeNodes(
                                catalog.departments.where(
                                  (d) => next == null || d.programId == next,
                                ),
                              );
                              setState(() {
                                _programId = next;
                                _departmentId = nextDepts.firstOrNull?.id;
                              });
                            },
                          ),
                          const SizedBox(height: 10),
                          _buildNodeSelector(
                            label: l10n.departmentLabel,
                            value: _departmentId,
                            items: departments,
                            onChanged: (next) =>
                                setState(() => _departmentId = next),
                          ),
                          const SizedBox(height: 10),
                          _buildStringSelector(
                            label: l10n.sessionLabel,
                            value: _selectedSessionCode,
                            items: StudentRegistrationScreen.allowedSessions,
                            onChanged: (next) {
                              if (next == null) return;
                              final nextTerms = _termsForSession(catalog, next);
                              setState(() {
                                _selectedSessionCode = next;
                                _termId = nextTerms.firstOrNull?.id;
                              });
                            },
                          ),
                          if (terms.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _buildNodeSelector(
                              label: l10n.termLabel,
                              value: _termId,
                              items: terms,
                              onChanged: (next) =>
                                  setState(() => _termId = next),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Section 4: Student Photo (Digital ID) & College ID Verification
                    SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SaicSectionHeader(
                            title: 'Student Photo (Digital ID Card)',
                          ),
                          const SizedBox(height: SaicSpacing.xs),
                          Text(
                            'Optional portrait photo shown on your Digital Student ID Card.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: SaicSpacing.sm),
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 28,
                                backgroundColor: scheme.primaryContainer,
                                backgroundImage: _studentPhotoFile != null
                                    ? MemoryImage(_studentPhotoFile!.bytes)
                                    : null,
                                child: _studentPhotoFile == null
                                    ? Icon(
                                        Icons.person_rounded,
                                        color: scheme.onPrimaryContainer,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: authState.isBusy
                                      ? null
                                      : _pickStudentPhoto,
                                  icon: const Icon(
                                    Icons.photo_camera_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _studentPhotoFile != null
                                        ? 'Change Student Photo'
                                        : 'Upload Student Photo',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          SaicSectionHeader(title: l10n.collegeIdSectionTitle),
                          const SizedBox(height: SaicSpacing.sm),
                          AuthCollegeIdField(
                            file: _collegeIdFile,
                            onPick: _attachCollegeId,
                            busy: authState.isBusy,
                            showRequiredError: _validationError != null,
                          ),
                        ],
                      ),
                    ),

                    if (_validationError != null ||
                        authState.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      SaicInlineFeedback(
                        message: _validationError ?? authState.errorMessage!,
                        tone: SaicTone.danger,
                      ),
                    ],
                    const SizedBox(height: 16),
                    AuthSubmitButton(
                      busy: authState.isBusy,
                      onPressed: _submit,
                      label: l10n.submitRegistrationButton,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
