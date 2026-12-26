import 'package:dio/dio.dart';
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

class StudentResultsScreen extends StatefulWidget {
  const StudentResultsScreen({super.key});

  @override
  State<StudentResultsScreen> createState() => _StudentResultsScreenState();
}

class _StudentResultsScreenState extends State<StudentResultsScreen> {
  late final StudentResultsCubit _cubit;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthBloc>().state.user;
    _cubit = StudentResultsCubit(
      modulesRepository: context.read<AcademicModulesRepository>(),
      dio: context.read<Dio>(),
      initialRoll: user?.studentIdNumber ?? '',
      departmentHint: user?.departmentName ?? user?.departmentCode,
    )..loadAll();
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Widget _buildBoardCard(
    BuildContext context,
    AppLocalizations l10n,
    StudentResultsState state,
  ) {
    final roll = state.boardRoll;
    final hasBoardRoll = RegExp(r'^\d{6,10}$').hasMatch(roll);
    if (!hasBoardRoll) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: SaicSpacing.md),
      child: SaicSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${l10n.studentExternalResults} · $roll',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Regulation',
                  initialValue: state.regulation,
                  onSelected: (reg) =>
                      _cubit.updateBoardOptions(regulation: reg),
                  itemBuilder: (ctx) => const [
                    PopupMenuItem(value: '2022', child: Text('Reg 2022')),
                    PopupMenuItem(value: '2016', child: Text('Reg 2016')),
                    PopupMenuItem(value: '2010', child: Text('Reg 2010')),
                  ],
                  child: SaicStatusChip(
                    label: 'Reg ${state.regulation}',
                    tone: SaicTone.info,
                  ),
                ),
              ],
            ),
            const SizedBox(height: SaicSpacing.xs),
            Wrap(
              spacing: SaicSpacing.xs,
              children: [
                ChoiceChip(
                  label: const Text('Diploma Engg'),
                  selected: state.curriculum == 'diploma_in_engineering',
                  onSelected: (_) => _cubit.updateBoardOptions(
                    curriculum: 'diploma_in_engineering',
                  ),
                ),
                ChoiceChip(
                  label: const Text('Diploma Textile'),
                  selected: state.curriculum == 'diploma_in_textile',
                  onSelected: (_) => _cubit.updateBoardOptions(
                    curriculum: 'diploma_in_textile',
                  ),
                ),
                ChoiceChip(
                  label: const Text('BSc'),
                  selected: state.curriculum == 'bsc_in_engineering',
                  onSelected: (_) => _cubit.updateBoardOptions(
                    curriculum: 'bsc_in_engineering',
                  ),
                ),
              ],
            ),
            const SizedBox(height: SaicSpacing.xs),
            if (state.curriculum == 'bsc_in_engineering')
              Text(
                'BSc results are published directly under Institution Results below.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              switch (state.boardResult) {
                AsyncLoading<Map<String, dynamic>?>() => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(),
                ),
                AsyncFailure<Map<String, dynamic>?>(:final message) => Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                AsyncSuccess<Map<String, dynamic>?>(:final data)
                    when data != null =>
                  () {
                    final sems =
                        (data['semesterResults'] as List<dynamic>?) ??
                        const <dynamic>[];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (data['institute'] is Map &&
                            data['institute']['name'] != null)
                          Text(
                            '${data['institute']['name']}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        const Divider(height: SaicSpacing.sm),
                        if (sems.isEmpty)
                          const Text(
                            'Result loaded; no semester GPA entries yet.',
                          )
                        else
                          ...sems.map((raw) {
                            final s = raw as Map<String, dynamic>;
                            final examList =
                                s['exam_results'] as List<dynamic>?;
                            final entry =
                                (examList != null && examList.isNotEmpty
                                    ? examList.first as Map<String, dynamic>
                                    : s);
                            final gpa = entry['gpa'] ?? entry['cgpa'] ?? '—';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Semester ${s['semester'] ?? s['term'] ?? '-'}',
                                  ),
                                  Text(
                                    'GPA: $gpa',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    );
                  }(),
                _ => const SizedBox.shrink(),
              },
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.examResultsTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _cubit.loadAll,
            child: BlocBuilder<StudentResultsCubit, StudentResultsState>(
              bloc: _cubit,
              builder: (context, state) {
                final boardCard = _buildBoardCard(context, l10n, state);
                return switch (state.campusResults) {
                  AsyncSuccess<List<StudentExamResultDto>>(data: final results) =>
                    results.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(SaicSpacing.md),
                            children: [
                              boardCard,
                              SaicSectionHeader(
                                title: l10n.studentInstitutionResults,
                              ),
                              const SizedBox(height: SaicSpacing.xs),
                              SaicEmptyState(
                                icon: Icons.grading_outlined,
                                title: l10n.examResultsTitle,
                                description: l10n.noResultsPublishedBody,
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.all(SaicSpacing.md),
                            children: [
                              boardCard,
                              SaicSectionHeader(
                                title: l10n.studentInstitutionResults,
                              ),
                              const SizedBox(height: SaicSpacing.xs),
                              ...results.indexed.map((entry) {
                                final index = entry.$1;
                                final res = entry.$2;
                                return SaicStaggeredEntrance(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: SaicSpacing.xs,
                                    ),
                                    child: SaicSurfaceCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          SaicDetailHeading(
                                            icon: Icons.grading_outlined,
                                            title:
                                                '${res.subjectCode} — ${res.title}',
                                            trailing:
                                                res.gradingConfigured &&
                                                    res.letterGrade != null
                                                ? SaicStatusChip(
                                                    label:
                                                        '${res.letterGrade} (${res.gradePoint ?? ''})',
                                                    tone: SaicTone.success,
                                                  )
                                                : null,
                                          ),
                                          const SizedBox(height: 4),
                                          ...res.components.map(
                                            (c) => Text(
                                              '${c.name}: ${c.marksObtained ?? '—'} / ${c.maxMarks}',
                                              style: Theme.of(
                                                context,
                                              ).textTheme.bodySmall,
                                            ),
                                          ),
                                          const Divider(height: SaicSpacing.sm),
                                          Text(
                                            'Total: ${res.totalObtained ?? '—'} / ${res.totalMaxMarks}${res.percentage != null ? ' (${res.percentage}%)' : ''}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          if (!res.gradingConfigured)
                                            Text(
                                              l10n.gradingNotConfiguredLabel,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                  AsyncFailure<List<StudentExamResultDto>>(:final message) =>
                    ListView(
                      padding: const EdgeInsets.all(SaicSpacing.md),
                      children: [
                        boardCard,
                        SaicErrorState(
                          message: message,
                          retryLabel: l10n.retryButton,
                          onRetry: _cubit.loadCampusResults,
                        ),
                      ],
                    ),
                  _ => const SaicLoadingView(),
                };
              },
            ),
          ),
        ),
      ),
    );
  }
}
