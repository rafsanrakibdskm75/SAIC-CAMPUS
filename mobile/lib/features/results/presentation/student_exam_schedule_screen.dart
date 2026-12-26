import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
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

class StudentExamScheduleScreen extends StatefulWidget {
  const StudentExamScheduleScreen({super.key});

  @override
  State<StudentExamScheduleScreen> createState() =>
      _StudentExamScheduleScreenState();
}

class _StudentExamScheduleScreenState extends State<StudentExamScheduleScreen> {
  late final AsyncDataCubit<List<StudentExamScheduleDto>> _cubit;

  @override
  void initState() {
    super.initState();
    final repo = context.read<AcademicModulesRepository>();
    _cubit = AsyncDataCubit(
      repo.fetchStudentExams,
      fallbackErrorMessage: 'Unable to load exam schedule.',
    );
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.examScheduleTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _cubit.refresh,
            child: BlocBuilder<
              AsyncDataCubit<List<StudentExamScheduleDto>>,
              AsyncDataState<List<StudentExamScheduleDto>>
            >(
              bloc: _cubit,
              builder: (context, state) => switch (state) {
                AsyncSuccess<List<StudentExamScheduleDto>>(data: final exams) =>
                  exams.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(SaicSpacing.md),
                          children: [
                            SaicEmptyState(
                              icon: Icons.event_available_outlined,
                              title: l10n.examScheduleTitle,
                              description: l10n.examScheduleEmptyBody,
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(SaicSpacing.md),
                          itemCount: exams.length,
                          separatorBuilder: (ctx, i) =>
                              const SizedBox(height: SaicSpacing.xs),
                          itemBuilder: (context, index) {
                            final exam = exams[index];
                            final examDate = DateTime.tryParse(
                              exam.examDateUtc ?? '',
                            );
                            final dateLabel = examDate == null
                                ? null
                                : DateFormat(
                                    'EEE, d MMM yyyy • hh:mm a',
                                    Localizations.localeOf(context).languageCode,
                                  ).format(
                                    examDate.toUtc().add(
                                      const Duration(hours: 6),
                                    ),
                                  );

                            return SaicStaggeredEntrance(
                              index: index,
                              child: Semantics(
                                container: true,
                                label:
                                    '${exam.subjectCode} ${exam.title} ${exam.venue ?? ''}',
                                child: SaicSurfaceCard(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const SaicIconBadge(
                                        icon: Icons.event_available_outlined,
                                      ),
                                      const SizedBox(width: SaicSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: SaicSpacing.xs,
                                              runSpacing: SaicSpacing.xxs,
                                              children: [
                                                SaicStatusChip(
                                                  label: exam.subjectCode,
                                                  tone: SaicTone.info,
                                                ),
                                                SaicStatusChip(
                                                  label: exam.termName,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(
                                              height: SaicSpacing.xs,
                                            ),
                                            Text(
                                              '${exam.title} — ${exam.subjectName}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                            if (dateLabel != null) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                dateLabel,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                            ],
                                            if (exam.venue != null &&
                                                exam.venue!.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                '${l10n.venueLabel}: ${exam.venue}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                AsyncFailure<List<StudentExamScheduleDto>>(:final message) =>
                  ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: _cubit.load,
                      ),
                    ],
                  ),
                _ => const SaicLoadingView(),
              },
            ),
          ),
        ),
      ),
    );
  }
}
