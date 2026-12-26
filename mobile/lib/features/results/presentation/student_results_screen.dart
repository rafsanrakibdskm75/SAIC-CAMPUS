import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../application/student_results_cubit.dart';
import '../data/board_results_repository.dart';
import '../domain/board_result_models.dart';

class StudentResultsScreen extends StatefulWidget {
  const StudentResultsScreen({
    super.key,
    this.cubit,
    this.boardRepository,
    this.initialTabIndex = 0,
  });

  /// Optional injected cubit for widget tests.
  final StudentResultsCubit? cubit;

  /// Optional injected board repository (defaults to Dio-backed repository).
  final BoardResultsRepository? boardRepository;

  /// Initial tab: 0 = College Exam, 1 = Board Exam (BTEB).
  final int initialTabIndex;

  @override
  State<StudentResultsScreen> createState() => _StudentResultsScreenState();
}

class _StudentResultsScreenState extends State<StudentResultsScreen>
    with SingleTickerProviderStateMixin {
  late final StudentResultsCubit _cubit;
  late final bool _ownsCubit;
  late final TabController _tabController;
  late final TextEditingController _rollController;
  String? _rollError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    if (widget.cubit != null) {
      _cubit = widget.cubit!;
      _ownsCubit = false;
    } else {
      final user = context.read<AuthBloc>().state.user;
      _cubit = StudentResultsCubit(
        modulesRepository: context.read<AcademicModulesRepository>(),
        dio: context.read<Dio>(),
        boardRepository: widget.boardRepository,
        initialRoll: user?.studentIdNumber ?? '',
        departmentHint: user?.departmentName ?? user?.departmentCode,
      )..loadAll();
      _ownsCubit = true;
    }
    _rollController = TextEditingController(text: _cubit.state.boardRoll);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _rollController.dispose();
    if (_ownsCubit) {
      _cubit.close();
    }
    super.dispose();
  }

  void _submitManualRoll() {
    final roll = _rollController.text.trim();
    if (!RegExp(r'^\d{6,10}$').hasMatch(roll)) {
      setState(() {
        _rollError = 'Enter a valid 6 to 10 digit BTEB roll number.';
      });
      return;
    }
    setState(() => _rollError = null);
    FocusScope.of(context).unfocus();
    _cubit.updateBoardOptions(boardRoll: roll);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.examResultsTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SaicSpacing.md,
                  SaicSpacing.sm,
                  SaicSpacing.md,
                  SaicSpacing.xs,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(SaicRadius.lg),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: TabBar(
                    controller: _tabController,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(SaicRadius.md),
                    ),
                    labelColor: scheme.onPrimary,
                    unselectedLabelColor: scheme.onSurfaceVariant,
                    labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    tabs: const [
                      Tab(
                        key: ValueKey('results_tab_college'),
                        text: 'College Exam',
                      ),
                      Tab(
                        key: ValueKey('results_tab_board'),
                        text: 'Board Exam',
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: BlocBuilder<StudentResultsCubit, StudentResultsState>(
                  bloc: _cubit,
                  builder: (context, state) {
                    return TabBarView(
                      controller: _tabController,
                      children: [
                        _CollegeExamTab(
                          state: state,
                          l10n: l10n,
                          onRefresh: _cubit.loadCampusResults,
                        ),
                        _BoardExamTab(
                          state: state,
                          rollController: _rollController,
                          rollError: _rollError,
                          onSearchRoll: _submitManualRoll,
                          onSelectCurriculum: (curriculumId) {
                            final matched = state.curriculums
                                .where((c) => c.id == curriculumId)
                                .firstOrNull;
                            _cubit.updateBoardOptions(
                              curriculum: curriculumId,
                              regulation: matched?.defaultRegulation,
                            );
                          },
                          onSelectRegulation: (reg) =>
                              _cubit.updateBoardOptions(regulation: reg),
                          onPullRefresh: _cubit.reloadCachedBoardResult,
                          onCheckForUpdate: _cubit.checkForBoardUpdate,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CollegeExamTab extends StatelessWidget {
  const _CollegeExamTab({
    required this.state,
    required this.l10n,
    required this.onRefresh,
  });

  final StudentResultsState state;
  final AppLocalizations l10n;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: switch (state.campusResults) {
        AsyncSuccess<List<StudentExamResultDto>>(data: final results) =>
          results.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: [
                    SaicEmptyState(
                      icon: Icons.grading_outlined,
                      title: 'College Exam Results',
                      description: l10n.noResultsPublishedBody,
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final res = results[index];
                    return SaicStaggeredEntrance(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                        child: _CollegeResultCard(result: res, l10n: l10n),
                      ),
                    );
                  },
                ),
        AsyncFailure<List<StudentExamResultDto>>(:final message) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(SaicSpacing.md),
          children: [
            SaicErrorState(
              message: message,
              retryLabel: l10n.retryButton,
              onRetry: onRefresh,
            ),
          ],
        ),
        _ => const SaicLoadingView(),
      },
    );
  }
}

class _CollegeResultCard extends StatelessWidget {
  const _CollegeResultCard({required this.result, required this.l10n});

  final StudentExamResultDto result;
  final AppLocalizations l10n;

  String _formatDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final s = raw.trim();
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final dateStr = _formatDate(result.examDate);
    final subtitleParts = <String>[
      if (result.subjectName.isNotEmpty) result.subjectName,
      if (result.termName.isNotEmpty) result.termName,
      if (dateStr.isNotEmpty) dateStr,
    ];

    return SaicSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SaicDetailHeading(
            icon: Icons.grading_outlined,
            title: result.subjectCode.isNotEmpty
                ? '${result.subjectCode} — ${result.title}'
                : result.title,
            trailing: result.gradingConfigured && result.letterGrade != null
                ? SaicStatusChip(
                    label: result.gradePoint != null
                        ? '${result.letterGrade} (${result.gradePoint})'
                        : result.letterGrade!,
                    tone: SaicTone.success,
                  )
                : null,
          ),
          if (subtitleParts.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitleParts.join(' · '),
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (result.components.isNotEmpty) ...[
            const SizedBox(height: SaicSpacing.xs),
            Wrap(
              spacing: SaicSpacing.xs,
              runSpacing: 4,
              children: result.components.map((c) {
                final text = c.maxMarks > 0
                    ? '${c.name}: ${c.marksObtained ?? '—'} / ${c.maxMarks}'
                    : '${c.name}: ${c.marksObtained ?? '—'}';
                return SaicStatusChip(label: text, tone: SaicTone.neutral);
              }).toList(),
            ),
          ],
          const Divider(height: SaicSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Marks: ${result.totalObtained ?? '—'} / ${result.totalMaxMarks}',
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (result.percentage != null)
                Text(
                  '${result.percentage!.toStringAsFixed(result.percentage! % 1 == 0 ? 0 : 1)}%',
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
            ],
          ),
          if (result.remarks != null && result.remarks!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Remarks: ${result.remarks!.trim()}',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (!result.gradingConfigured) ...[
            const SizedBox(height: 4),
            Text(
              l10n.gradingNotConfiguredLabel,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BoardExamTab extends StatelessWidget {
  const _BoardExamTab({
    required this.state,
    required this.rollController,
    required this.rollError,
    required this.onSearchRoll,
    required this.onSelectCurriculum,
    required this.onSelectRegulation,
    required this.onPullRefresh,
    required this.onCheckForUpdate,
  });

  final StudentResultsState state;
  final TextEditingController rollController;
  final String? rollError;
  final VoidCallback onSearchRoll;
  final ValueChanged<String> onSelectCurriculum;
  final ValueChanged<String> onSelectRegulation;
  final Future<void> Function() onPullRefresh;
  final Future<void> Function() onCheckForUpdate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final curriculums = state.curriculums.isNotEmpty
        ? state.curriculums
        : BoardCurriculumCatalog.fallbackCurriculums;
    final selectedCurriculum = curriculums.any((c) => c.id == state.curriculum)
        ? state.curriculum
        : curriculums.first.id;
    final selectedRegulation =
        BoardCurriculumCatalog.supportedRegulations.contains(state.regulation)
        ? state.regulation
        : '2022';

    return RefreshIndicator(
      onRefresh: onPullRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(SaicSpacing.md),
        children: [
          SaicSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BTEB Board Result Lookup',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Saved on server for instant access. Press Check for Update to fetch latest changes from BTEB.',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: SaicSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('board_roll_input'),
                        controller: rollController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => onSearchRoll(),
                        decoration: InputDecoration(
                          labelText: 'BTEB Roll Number (6–10 digits)',
                          hintText: 'e.g. 700123',
                          errorText: rollError,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: SaicSpacing.xs),
                    FilledButton.icon(
                      key: const ValueKey('board_search_button'),
                      onPressed: onSearchRoll,
                      icon: const Icon(Icons.search, size: 18),
                      label: const Text('Search'),
                    ),
                  ],
                ),
                const SizedBox(height: SaicSpacing.sm),
                DropdownButtonFormField<String>(
                  key: const ValueKey('board_curriculum_dropdown'),
                  initialValue: selectedCurriculum,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Exam / Curriculum',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: curriculums
                      .map(
                        (c) => DropdownMenuItem<String>(
                          value: c.id,
                          child: Text(
                            c.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) onSelectCurriculum(val);
                  },
                ),
                const SizedBox(height: SaicSpacing.sm),
                Text(
                  'Regulation',
                  style: textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: SaicSpacing.xs,
                  runSpacing: SaicSpacing.xs,
                  children: BoardCurriculumCatalog.supportedRegulations.map((
                    reg,
                  ) {
                    final label = reg == '0' ? 'None (0)' : reg;
                    return ChoiceChip(
                      key: ValueKey('board_reg_$reg'),
                      label: Text(label),
                      selected: selectedRegulation == reg,
                      onSelected: (_) => onSelectRegulation(reg),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: SaicSpacing.md),
          if (state.boardFeedback != null) ...[
            _BoardFeedbackBanner(feedback: state.boardFeedback!),
            const SizedBox(height: SaicSpacing.sm),
          ],
          _buildBoardResultBody(context, curriculums),
        ],
      ),
    );
  }

  Widget _buildBoardResultBody(
    BuildContext context,
    List<BoardCurriculumDto> curriculums,
  ) {
    final resultState = state.boardResult;
    final existing = resultState.valueOrNull;

    if (resultState is AsyncLoading<BoardResultDto?> && existing == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: SaicSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (resultState is AsyncFailure<BoardResultDto?> && existing == null) {
      return SaicErrorState(
        message: resultState.message,
        retryLabel: 'Retry',
        onRetry: onPullRefresh,
      );
    }

    if (existing == null) {
      return const SaicEmptyState(
        icon: Icons.school_outlined,
        title: 'Search Board Result',
        description:
            'Enter your 6 to 10 digit BTEB roll number, choose your curriculum and regulation, and tap Search.',
      );
    }

    return _BoardResultDetailCard(
      result: existing,
      curriculums: curriculums,
      isRefreshing: state.isRefreshingBoard,
      onCheckForUpdate: onCheckForUpdate,
    );
  }
}

class _BoardFeedbackBanner extends StatelessWidget {
  const _BoardFeedbackBanner({required this.feedback});

  final BoardRefreshFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (feedback.kind) {
      BoardFeedbackKind.retrievedNew => (SaicTone.success, Icons.check_circle_outline),
      BoardFeedbackKind.updated => (SaicTone.success, Icons.system_update_alt),
      BoardFeedbackKind.noChanges => (SaicTone.info, Icons.verified_outlined),
      BoardFeedbackKind.unavailable => (SaicTone.warning, Icons.cloud_off_outlined),
    };
    final colors = SaicSemanticColors.resolve(context, tone);

    return Container(
      key: const ValueKey('board_feedback_banner'),
      padding: const EdgeInsets.symmetric(
        horizontal: SaicSpacing.sm,
        vertical: SaicSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(SaicRadius.md),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colors.foreground),
          const SizedBox(width: SaicSpacing.xs),
          Expanded(
            child: Text(
              feedback.message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardResultDetailCard extends StatelessWidget {
  const _BoardResultDetailCard({
    required this.result,
    required this.curriculums,
    required this.isRefreshing,
    required this.onCheckForUpdate,
  });

  final BoardResultDto result;
  final List<BoardCurriculumDto> curriculums;
  final bool isRefreshing;
  final Future<void> Function() onCheckForUpdate;

  String _formatTimestamp(DateTime? dt) {
    if (dt == null) return 'Unknown';
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final curriculumLabel = BoardCurriculumCatalog.labelFor(
      result.curriculumId,
      curriculums,
    );

    final inst = result.institute;
    final instituteText = inst != null
        ? [
            if (inst.name != null) inst.name!,
            if (inst.code != null) '(${inst.code})',
          ].join(' ')
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SaicSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            SaicStatusChip(
                              label: result.cached
                                  ? 'Saved on server'
                                  : 'Freshly synced',
                              tone: result.stale
                                  ? SaicTone.warning
                                  : SaicTone.info,
                            ),
                            SaicStatusChip(
                              label: 'Reg ${result.regulation}',
                              tone: SaicTone.neutral,
                            ),
                          ],
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                        Text(
                          'Roll: ${result.roll}',
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          curriculumLabel,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SaicSpacing.xs),
                  OutlinedButton.icon(
                    key: const ValueKey('board_check_update_button'),
                    onPressed: isRefreshing ? null : onCheckForUpdate,
                    icon: isRefreshing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync, size: 16),
                    label: Text(
                      isRefreshing ? 'Checking...' : 'Check for Update',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SaicSpacing.xs),
              if (instituteText != null && instituteText.isNotEmpty)
                Text(
                  'Institute: $instituteText',
                  style: textTheme.bodySmall,
                ),
              if (result.deptCode != null)
                Text(
                  'Department Code: ${result.deptCode}',
                  style: textTheme.bodySmall,
                ),
              const SizedBox(height: 6),
              Text(
                'Last synced: ${_formatTimestamp(result.lastFetchedAt)}',
                key: const ValueKey('board_last_synced_text'),
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (result.lastChangedAt != null &&
                  result.lastChangedAt != result.lastFetchedAt)
                Text(
                  'Last result change: ${_formatTimestamp(result.lastChangedAt)}',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const Divider(height: SaicSpacing.md),
              if (result.semesterResults.isEmpty)
                Text(
                  'Result record loaded; no semester GPA entries published yet.',
                  style: textTheme.bodySmall,
                )
              else
                ...result.semesterResults.map(
                  (sem) => _SemesterRow(semester: sem),
                ),
            ],
          ),
        ),
        const SizedBox(height: SaicSpacing.sm),
        _FailedSubjectsCard(failedSubjects: result.currentFailedSubjects),
      ],
    );
  }
}

class _SemesterRow extends StatelessWidget {
  const _SemesterRow({required this.semester});

  final BoardSemesterResultDto semester;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final statusLabel = semester.isReferred
        ? 'REFERRED'
        : (semester.isPassed ? 'PASSED' : (semester.status ?? 'PENDING').toUpperCase());
    final statusTone = semester.isReferred
        ? SaicTone.warning
        : (semester.isPassed ? SaicTone.success : SaicTone.neutral);

    final metaParts = <String>[
      if (semester.displayDate != null) semester.displayDate!,
      if (semester.promotionType != null) semester.promotionType!,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Semester ${semester.semester}',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (metaParts.isNotEmpty)
                      Text(
                        metaParts.join(' · '),
                        style: textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (semester.displayGpa != null) ...[
                Text(
                  'GPA ${semester.displayGpa}',
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: SaicSpacing.xs),
              ],
              SaicStatusChip(label: statusLabel, tone: statusTone),
            ],
          ),
          if (semester.failedSubjects.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: semester.failedSubjects.map((f) {
                final label = [
                  if (f.subCode != null) f.subCode!,
                  if (f.subName != null) f.subName!,
                  if (f.type != null) '(${f.type})',
                ].join(' ');
                return SaicStatusChip(label: label, tone: SaicTone.danger);
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _FailedSubjectsCard extends StatelessWidget {
  const _FailedSubjectsCard({required this.failedSubjects});

  final List<BoardFailedSubjectDto> failedSubjects;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (failedSubjects.isEmpty) {
      return SaicSurfaceCard(
        child: Row(
          children: [
            const SaicIconBadge(
              icon: Icons.verified_outlined,
              size: 36,
              iconSize: 18,
              tone: SaicTone.success,
            ),
            const SizedBox(width: SaicSpacing.sm),
            Expanded(
              child: Text(
                'All clear — no pending referred or failed subjects.',
                style: textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SaicSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SaicDetailHeading(
            icon: Icons.warning_amber_rounded,
            title: 'Current Referred / Failed Subjects (${failedSubjects.length})',
          ),
          const SizedBox(height: SaicSpacing.xs),
          ...failedSubjects.map((f) {
            final details = <String>[
              if (f.originSemester != null) 'Sem ${f.originSemester}',
              if (f.type != null) f.type!,
            ];
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        if (f.subCode != null) f.subCode!,
                        if (f.subName != null) f.subName!,
                      ].join(' — '),
                      style: textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (details.isNotEmpty)
                    SaicStatusChip(
                      label: details.join(' · '),
                      tone: SaicTone.danger,
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
