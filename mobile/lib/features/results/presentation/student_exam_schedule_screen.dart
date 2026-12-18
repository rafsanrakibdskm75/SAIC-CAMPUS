import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../../core/widgets/saic_app_bar.dart';

final studentExamScheduleProvider =
    FutureProvider<List<StudentExamScheduleDto>>((ref) async {
      ref.watch(authControllerProvider.select((s) => s.user?.id));
      return ref.read(academicModulesRepositoryProvider).fetchStudentExams();
    }, retry: (retryCount, error) => null);

class StudentExamScheduleScreen extends ConsumerWidget {
  const StudentExamScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final examsAsync = ref.watch(studentExamScheduleProvider);

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.examScheduleTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(studentExamScheduleProvider.future),
          child: examsAsync.when(
            data: (exams) {
              if (exams.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: [
                    SaicEmptyState(
                      icon: Icons.event_available_outlined,
                      title: l10n.examScheduleTitle,
                      description: l10n.examScheduleEmptyBody,
                    ),
                  ],
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(SaicSpacing.md),
                itemCount: exams.length,
                separatorBuilder: (ctx, i) =>
                    const SizedBox(height: SaicSpacing.xs),
                itemBuilder: (context, index) {
                  final exam = exams[index];
                  final examDate = DateTime.tryParse(exam.examDateUtc ?? '');
                  final dateLabel = examDate == null
                      ? null
                      : DateFormat(
                          'EEE, d MMM yyyy • hh:mm a',
                          Localizations.localeOf(context).languageCode,
                        ).format(examDate.toUtc().add(const Duration(hours: 6)));

                  return SaicStaggeredEntrance(
                    index: index,
                    child: Semantics(
                      container: true,
                      label:
                          '${exam.subjectCode} ${exam.title} ${exam.venue ?? ''}',
                      child: SaicSurfaceCard(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SaicIconBadge(
                              icon: Icons.event_available_outlined,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: SaicSpacing.xs,
                                    runSpacing: SaicSpacing.xxs,
                                    children: [
                                      SaicStatusChip(
                                        label: exam.subjectCode,
                                        tone: SaicTone.info,
                                      ),
                                      SaicStatusChip(label: exam.termName),
                                    ],
                                  ),
                                  const SizedBox(height: SaicSpacing.xs),
                                  Text(
                                    '${exam.title} — ${exam.subjectName}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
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
                                            fontWeight: FontWeight.w600,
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
              );
            },
            loading: () => const SaicLoadingView(),
            error: (err, _) => ListView(
              padding: const EdgeInsets.all(SaicSpacing.md),
              children: [
                SaicErrorState(
                  message: err.toString(),
                  retryLabel: l10n.retryButton,
                  onRetry: () => ref.invalidate(studentExamScheduleProvider),
                ),
              ],
            ),
          ),
        ),
      )
      ),
    );
  }
}
