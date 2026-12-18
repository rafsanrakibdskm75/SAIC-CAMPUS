import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/password_strength_indicator.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_controller.dart';
import '../data/auth_repository.dart';
import 'college_id_picker.dart';
import 'auth_form_widgets.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../core/widgets/saic_app_bar.dart';

class StudentRegistrationScreen extends ConsumerStatefulWidget {
  const StudentRegistrationScreen({super.key});

  @override
  ConsumerState<StudentRegistrationScreen> createState() =>
      _StudentRegistrationScreenState();
}

class _StudentRegistrationScreenState
    extends ConsumerState<StudentRegistrationScreen> {
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _passwordController = TextEditingController();

  AcademicCatalogDto? _catalog;
  String? _loadError;
  String? _programId;
  String? _departmentId;
  String? _sessionId;
  String? _termId;
  String? _batchId;
  String? _sectionId;
  String? _branchId;
  PickedCollegeIdFile? _collegeIdFile;
  String? _validationError;
  bool _isPreRegistered = false;
  bool _isLookingUp = false;
  String? _lookupMessage;
  bool _lookupError = false;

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

  Future<void> _loadCatalog() async {
    try {
      final catalog = await ref
          .read(authRepositoryProvider)
          .fetchAcademicCatalog();
      if (!mounted) return;
      final firstProg = catalog.programs.firstOrNull?.id;
      final depts = catalog.departments
          .where((d) => d.programId == firstProg)
          .toList();
      final firstDept =
          (depts.firstOrNull ?? catalog.departments.firstOrNull)?.id;
      final firstSession = catalog.sessions.firstOrNull?.id;
      final terms = catalog.terms
          .where((t) => t.sessionId == firstSession)
          .toList();
      final firstTerm = (terms.firstOrNull ?? catalog.terms.firstOrNull)?.id;
      final batches = catalog.batches
          .where(
            (b) => b.departmentId == firstDept && b.sessionId == firstSession,
          )
          .toList();
      final firstBatch =
          (batches.firstOrNull ?? catalog.batches.firstOrNull)?.id;
      final sections = catalog.sections
          .where((s) => s.batchId == firstBatch)
          .toList();
      final firstSection =
          (sections.firstOrNull ?? catalog.sections.firstOrNull)?.id;

      setState(() {
        _catalog = catalog;
        _branchId = catalog.branches.firstOrNull?.id;
        _programId = firstProg;
        _departmentId = firstDept;
        _sessionId = firstSession;
        _termId = firstTerm;
        _batchId = firstBatch;
        _sectionId = firstSection;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
      });
    }
  }

  Widget _buildSelector({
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
                    item.displayLabel,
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

  Future<void> _attachCollegeId() async {
    final picker = ref.read(collegeIdPickerProvider);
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
      setState(() {
        _validationError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _validationError =
            'Unable to attach College ID image. Please try again.';
      });
    }
  }

  Future<void> _lookupStudentId() async {
    final sid = _studentIdController.text.trim();
    if (sid.length < 2) {
      setState(() {
        _isPreRegistered = false;
        _lookupMessage = null;
        _lookupError = false;
      });
      return;
    }
    setState(() {
      _isLookingUp = true;
      _lookupMessage = null;
      _lookupError = false;
    });
    try {
      final lookup = ref.read(studentLookupProvider);
      final result = await lookup(sid);
      if (!mounted) return;
      if (result.alreadyRegistered) {
        setState(() {
          _isPreRegistered = false;
          _lookupError = true;
          _lookupMessage = 'An account for this College Student ID / Roll already exists. Please Sign In instead.';
        });
        return;
      }
      if (result.found && result.student != null) {
        final s = result.student!;
        _fullNameController.text = (s['fullName'] as String?) ?? '';
        final phone = (s['phone'] as String?) ?? '';
        if (phone.isNotEmpty) {
          _phoneController.text = phone;
        }
        final sessionId = s['sessionId'] as String?;
        final matchingTerm = _catalog?.terms
            .where((t) => t.sessionId == sessionId)
            .firstOrNull;
        setState(() {
          _isPreRegistered = true;
          _programId = s['programId'] as String? ?? _programId;
          _departmentId = s['departmentId'] as String? ?? _departmentId;
          _sessionId = sessionId ?? _sessionId;
          _termId = matchingTerm?.id ?? _termId;
          _batchId = s['batchId'] as String? ?? _batchId;
          _sectionId = s['sectionId'] as String? ?? _sectionId;
          _validationError = null;
          _lookupError = false;
          _lookupMessage = 'Student record found! Details auto-filled — just enter your Gmail/Email & Password to activate.';
        });
      } else {
        setState(() {
          _isPreRegistered = false;
          _lookupError = false;
          _lookupMessage = 'ID not pre-registered yet — please complete all fields and attach your College ID.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPreRegistered = false;
        _lookupMessage = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLookingUp = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    final file = _collegeIdFile;
    if (_programId == null ||
        _departmentId == null ||
        _sessionId == null ||
        _batchId == null ||
        _sectionId == null ||
        (!_isPreRegistered && file == null)) {
      setState(() {
        _validationError = _isPreRegistered
            ? 'Please enter your Gmail/Email and Password to activate your account.'
            : 'Please complete all academic selections and attach your College ID image.';
      });
      return;
    }

    setState(() {
      _validationError = null;
    });

    await ref
        .read(authControllerProvider.notifier)
        .registerStudent(
          StudentRegistrationInput(
            fullName: _fullNameController.text,
            email: _emailController.text,
            phone: _phoneController.text,
            password: _passwordController.text,
            studentIdNumber: _studentIdController.text,
            programId: _programId!,
            departmentId: _departmentId!,
            sessionId: _sessionId!,
            termId: _termId,
            batchId: _batchId!,
            sectionId: _sectionId!,
            branchId: _branchId,
            collegeIdBytes: file?.bytes,
            collegeIdFilename: file?.filename,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final catalog = _catalog;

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
                      _buildSelector(
                        label: l10n.authCampusBranch,
                        value: _branchId,
                        items: catalog.branches,
                        onChanged: (next) => setState(() => _branchId = next),
                      ),
                      const SizedBox(height: 10),
                    ],
                    SaicSectionHeader(title: l10n.authPersonalDetails),
                    const SizedBox(height: SaicSpacing.sm),
                    TextField(
                      controller: _fullNameController,
                      decoration: InputDecoration(
                        labelText: l10n.fullNameLabel,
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
                        labelText: l10n.phoneLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final field = TextField(
                          controller: _studentIdController,
                          onSubmitted: (_) {
                            if (!_isLookingUp) _lookupStudentId();
                          },
                          decoration: InputDecoration(
                            labelText: l10n.studentIdLabel,
                            border: const OutlineInputBorder(),
                          ),
                        );
                        final action = OutlinedButton(
                          onPressed: _isLookingUp ? null : _lookupStudentId,
                          child: Text(_isLookingUp ? '…' : l10n.authAutoFill),
                        );
                        if (constraints.maxWidth <
                            420 *
                                MediaQuery.textScalerOf(context).scale(14) /
                                14) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              field,
                              const SizedBox(height: SaicSpacing.xs),
                              action,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: field),
                            const SizedBox(width: SaicSpacing.xs),
                            action,
                          ],
                        );
                      },
                    ),
                    if (_lookupMessage != null) ...[
                      const SizedBox(height: 8),
                      SaicInlineFeedback(
                        message: _lookupMessage!,
                        tone: _lookupError
                            ? SaicTone.danger
                            : _isPreRegistered
                            ? SaicTone.success
                            : SaicTone.info,
                      ),
                    ],
                    const SizedBox(height: 10),
                    SaicSectionHeader(title: l10n.authAccountDetails),
                    const SizedBox(height: SaicSpacing.sm),
                    AuthPasswordField(
                      controller: _passwordController,
                      label: l10n.passwordLabel,
                    ),
                    PasswordStrengthIndicator(controller: _passwordController),
                    const SizedBox(height: 12),
                    SaicSectionHeader(title: l10n.authAcademicDetails),
                    const SizedBox(height: SaicSpacing.sm),
                    _buildSelector(
                      label: l10n.programLabel,
                      value: _programId,
                      items: catalog.programs,
                      onChanged: (next) {
                        final depts = catalog.departments
                            .where((d) => d.programId == next)
                            .toList();
                        final nextDept = depts.firstOrNull?.id;
                        final batches = catalog.batches
                            .where(
                              (b) =>
                                  b.departmentId == nextDept &&
                                  b.sessionId == _sessionId,
                            )
                            .toList();
                        final nextBatch = batches.firstOrNull?.id;
                        final sections = catalog.sections
                            .where((s) => s.batchId == nextBatch)
                            .toList();
                        setState(() {
                          _programId = next;
                          _departmentId = nextDept;
                          _batchId = nextBatch;
                          _sectionId = sections.firstOrNull?.id;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    _buildSelector(
                      label: l10n.departmentLabel,
                      value: _departmentId,
                      items: catalog.departments
                          .where(
                            (d) =>
                                _programId == null || d.programId == _programId,
                          )
                          .toList(),
                      onChanged: (next) {
                        final batches = catalog.batches
                            .where(
                              (b) =>
                                  b.departmentId == next &&
                                  b.sessionId == _sessionId,
                            )
                            .toList();
                        final nextBatch = batches.firstOrNull?.id;
                        final sections = catalog.sections
                            .where((s) => s.batchId == nextBatch)
                            .toList();
                        setState(() {
                          _departmentId = next;
                          _batchId = nextBatch;
                          _sectionId = sections.firstOrNull?.id;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    _buildSelector(
                      label: l10n.sessionLabel,
                      value: _sessionId,
                      items: catalog.sessions,
                      onChanged: (next) {
                        final terms = catalog.terms
                            .where((t) => t.sessionId == next)
                            .toList();
                        final batches = catalog.batches
                            .where(
                              (b) =>
                                  b.departmentId == _departmentId &&
                                  b.sessionId == next,
                            )
                            .toList();
                        final nextBatch = batches.firstOrNull?.id;
                        final sections = catalog.sections
                            .where((s) => s.batchId == nextBatch)
                            .toList();
                        setState(() {
                          _sessionId = next;
                          _termId = terms.firstOrNull?.id;
                          _batchId = nextBatch;
                          _sectionId = sections.firstOrNull?.id;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    _buildSelector(
                      label: l10n.termLabel,
                      value: _termId,
                      items: catalog.terms
                          .where(
                            (t) =>
                                _sessionId == null || t.sessionId == _sessionId,
                          )
                          .toList(),
                      onChanged: (next) => setState(() => _termId = next),
                    ),
                    const SizedBox(height: 10),
                    _buildSelector(
                      label: l10n.batchLabel,
                      value: _batchId,
                      items: catalog.batches
                          .where(
                            (b) =>
                                (_departmentId == null ||
                                    b.departmentId == _departmentId) &&
                                (_sessionId == null ||
                                    b.sessionId == _sessionId),
                          )
                          .toList(),
                      onChanged: (next) {
                        final sections = catalog.sections
                            .where((s) => s.batchId == next)
                            .toList();
                        setState(() {
                          _batchId = next;
                          _sectionId = sections.firstOrNull?.id;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    _buildSelector(
                      label: l10n.sectionLabel,
                      value: _sectionId,
                      items: catalog.sections
                          .where(
                            (s) => _batchId == null || s.batchId == _batchId,
                          )
                          .toList(),
                      onChanged: (next) => setState(() => _sectionId = next),
                    ),
                    const SizedBox(height: 14),
                    SaicSectionHeader(title: l10n.collegeIdSectionTitle),
                    const SizedBox(height: SaicSpacing.sm),
                    AuthCollegeIdField(
                      file: _collegeIdFile,
                      onPick: _attachCollegeId,
                      busy: authState.isBusy,
                      showRequiredError:
                          _validationError != null && !_isPreRegistered,
                    ),
                    if (_validationError != null ||
                        authState.errorMessage != null) ...[
                      const SizedBox(height: 10),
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
