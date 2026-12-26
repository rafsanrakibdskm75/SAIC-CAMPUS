import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../authentication/data/auth_repository.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../app/theme/saic_tokens.dart';
import '../../../l10n/app_localizations.dart';
import 'guide_cohort_selection.dart';

class GuideStudentsScreen extends StatefulWidget {
  const GuideStudentsScreen({super.key});

  @override
  State<GuideStudentsScreen> createState() => _GuideStudentsScreenState();
}

class _GuideStudentsScreenState extends State<GuideStudentsScreen> {
  final _rollController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  AcademicCatalogDto? _catalog;
  List<Map<String, dynamic>> _preRegistered = const [];
  String? _branchId;
  GuideCohortSelection? _cohort;
  bool _feedbackError = false;
  bool _loading = false;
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
    final authRepo = context.read<AuthRepository>();
    final dio = context.read<Dio>();
    if (mounted) setState(() => _loading = true);
    try {
      final catalog = await authRepo.fetchAcademicCatalog();
      final res = await dio.get<Map<String, dynamic>>(
        '/teachers/me/students/pre-registered',
      );
      final raw =
          (res.data?['data']?['items'] as List<dynamic>?) ?? const <dynamic>[];
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _preRegistered = raw.cast<Map<String, dynamic>>();
        _branchId ??= catalog.branches.firstOrNull?.id;
        _cohort = GuideCohortSelection(catalog, previous: _cohort);
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _feedbackError = true;
        _feedback = SaicApiError.message(
          err,
          fallback: 'Unable to load guide student records.',
        );
      });
    }
  }

  Future<void> _saveStudent() async {
    final cohort = _cohort;
    if (_busy) return;
    if (_rollController.text.trim().length < 2 ||
        _nameController.text.trim().length < 2 ||
        cohort == null ||
        !cohort.isComplete) {
      setState(() {
        _feedbackError = true;
        _feedback = AppLocalizations.of(context)!.guideRequiredFields;
      });
      return;
    }
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      await context.read<Dio>().post<Map<String, dynamic>>(
        '/teachers/me/students/pre-register',
        data: <String, dynamic>{
          'studentIdNumber': _rollController.text.trim(),
          'fullName': _nameController.text.trim(),
          'phone': _phoneController.text.trim(),
          'programId': cohort.programId,
          'departmentId': cohort.departmentId,
          'sessionId': cohort.sessionId,
          'batchId': cohort.batchId,
          'sectionId': cohort.sectionId,
          if (_branchId != null) 'branchId': _branchId,
          if (cohort.termId != null) 'termId': cohort.termId,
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
        _feedbackError = false;
        _feedback = _createAccount
            ? AppLocalizations.of(context)!.guideAccountCreated
            : AppLocalizations.of(context)!.guideSaved;
      });
      await _load();
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _feedbackError = true;
        _feedback = classifyDioException(err).message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _feedbackError = true;
        _feedback = 'Could not save student record. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _selector(
    String label,
    List<AcademicNodeDto> nodes,
    String? value,
    ValueChanged<String?> onChanged,
    String parentKey,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$label:$parentKey:$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: nodes
            .map(
              (n) => DropdownMenuItem(
                value: n.id,
                child: Text(n.displayLabel, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: _busy || nodes.isEmpty
            ? null
            : (v) => setState(() => onChanged(v)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    final cohort = _cohort;
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.guideStudentsTitle)),
      body: SaicLayeredBody(
        child: catalog == null
            ? Center(
                child: !_loading && _feedback != null
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SaicInlineFeedback(
                              message: _feedback!,
                              tone: SaicTone.danger,
                            ),
                            TextButton(
                              onPressed: _load,
                              child: Text(l10n.retryButton),
                            ),
                          ],
                        ),
                      )
                    : const CircularProgressIndicator(),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SaicStaggeredEntrance(
                    index: 0,
                    child: SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicSectionHeader(title: l10n.guideAddStudent),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _rollController,
                            decoration: InputDecoration(
                              labelText: l10n.guideRollLabel,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _nameController,
                            decoration: InputDecoration(
                              labelText: l10n.fullNameLabel,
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
                          const SizedBox(height: 10),
                          if (catalog.branches.isNotEmpty)
                            _selector(
                              l10n.authCampusBranch,
                              catalog.branches,
                              _branchId,
                              (v) => _branchId = v,
                              '',
                            ),
                          if (cohort != null) ...[
                            _selector(
                              l10n.programLabel,
                              catalog.programs,
                              cohort.programId,
                              cohort.selectProgram,
                              '',
                            ),
                            _selector(
                              l10n.departmentLabel,
                              cohort.departments,
                              cohort.departmentId,
                              cohort.selectDepartment,
                              cohort.programId ?? '',
                            ),
                            _selector(
                              l10n.sessionLabel,
                              cohort.sessions,
                              cohort.sessionId,
                              cohort.selectSession,
                              cohort.programId ?? '',
                            ),
                            if (cohort.terms.isNotEmpty)
                              _selector(
                                l10n.termLabel,
                                cohort.terms,
                                cohort.termId,
                                cohort.selectTerm,
                                cohort.sessionId ?? '',
                              ),
                            _selector(
                              l10n.batchLabel,
                              cohort.batches,
                              cohort.batchId,
                              cohort.selectBatch,
                              '${cohort.departmentId}:${cohort.sessionId}',
                            ),
                            _selector(
                              l10n.sectionLabel,
                              cohort.sections,
                              cohort.sectionId,
                              cohort.selectSection,
                              cohort.batchId ?? '',
                            ),
                          ],
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _createAccount,
                            onChanged: (v) =>
                                setState(() => _createAccount = v ?? false),
                            title: Text(l10n.guideCreateAccount),
                          ),
                          if (_createAccount) ...[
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
                              controller: _passwordController,
                              obscureText: true,
                              decoration: InputDecoration(
                                labelText: l10n.guideInitialPassword,
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (_feedback != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: SaicInlineFeedback(
                                message: _feedback!,
                                tone: _feedbackError
                                    ? SaicTone.danger
                                    : SaicTone.success,
                              ),
                            ),
                          FilledButton(
                            onPressed: _busy ? null : _saveStudent,
                            child: Text(_busy ? '…' : l10n.guideSaveStudent),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SaicSectionHeader(
                    title: '${l10n.guidePreRegistered} (${_preRegistered.length})',
                  ),
                  const SizedBox(height: 8),
                  ..._preRegistered.indexed.map(
                    (entry) {
                      final index = entry.$1;
                      final p = entry.$2;
                      return SaicStaggeredEntrance(
                        index: index + 1,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
                          child: SaicSurfaceCard(
                            child: Row(
                              children: [
                                const SaicIconBadge(
                                  icon: Icons.school_outlined,
                                  size: 40,
                                  iconSize: 20,
                                ),
                                const SizedBox(width: SaicSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${p['full_name']} (${p['student_id_number']})',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        '${p['department_code']} · ${p['batch_code']}/${p['section_code']}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: SaicSpacing.xs),
                                SaicStatusChip(
                                  label: p['claimed_by_user_id'] != null
                                      ? l10n.guideActive
                                      : l10n.guideWaiting,
                                  tone: p['claimed_by_user_id'] != null
                                      ? SaicTone.success
                                      : SaicTone.neutral,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }
}
