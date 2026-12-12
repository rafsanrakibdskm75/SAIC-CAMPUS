import 'package:flutter_riverpod/flutter_riverpod.dart';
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

final studentAttendanceProvider =
    FutureProvider<CachedResourceResult<StudentAttendanceSummaryDto>>((
      ref,
    ) async {
      final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
      return ref
          .read(academicModulesRepositoryProvider)
          .fetchStudentAttendanceCached(userId ?? '');
    }, retry: (retryCount, error) => null);

class StudentAttendanceScreen extends ConsumerWidget {
  const StudentAttendanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final attendanceAsync = ref.watch(studentAttendanceProvider);

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.attendanceOverviewTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(studentAttendanceProvider.future),
          child: attendanceAsync.when(
            data: (result) {
              final summary = result.data;
              if (summary.totalSessions == 0) {
                return ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: [
                    if (result.isFromCache) ...[
                      SaicSurfaceCard(
                        child: Text(
                          l10n.offlineCachedBanner,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.sm),
                    ],
                    SaicEmptyState(
                      icon: Icons.fact_check_outlined,
                      title: l10n.attendanceOverviewTitle,
                      description: l10n.attendanceNoSessionsBody,
                    ),
                  ],
                );
              }
              return ListView(
                padding: const EdgeInsets.all(SaicSpacing.md),
                children: [
                  if (result.isFromCache) ...[
                    SaicSurfaceCard(
                      child: Row(
                        children: [
                          const Icon(Icons.cloud_off_outlined, size: 16),
                          const SizedBox(width: SaicSpacing.xs),
                          Expanded(
                            child: Text(
                              l10n.offlineCachedBanner,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SaicSpacing.sm),
                  ],
                  SaicStaggeredEntrance(
                    index: 0,
                    child: SaicMetricTile(
                      icon: Icons.fact_check_outlined,
                      label: l10n.overallAttendanceLabel,
                      value: '${summary.percentage}%',
                      subtitle:
                          '${summary.attendedSessions} / ${summary.totalSessions}',
                      progress: summary.percentage / 100,
                    ),
                  ),
                  const SizedBox(height: SaicSpacing.md),
                  ...summary.subjects.indexed.map(
                    (entry) {
                      final index = entry.$1;
                      final sub = entry.$2;
                      return SaicStaggeredEntrance(
                        index: index + 1,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
                          child: SaicSurfaceCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    SaicIconBadge(
                                      icon: Icons.menu_book_outlined,
                                      size: 40,
                                      iconSize: 20,
                                      tone: sub.percentage >= 75
                                          ? SaicTone.success
                                          : SaicTone.warning,
                                    ),
                                    const SizedBox(width: SaicSpacing.sm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${sub.subjectCode} — ${sub.subjectName}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(
                                            'P: ${sub.present} • L: ${sub.late} • A: ${sub.absent} • E: ${sub.excused}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: SaicSpacing.xs),
                                    SaicStatusChip(
                                      label: '${sub.percentage}%',
                                      tone: sub.percentage >= 75
                                          ? SaicTone.success
                                          : SaicTone.warning,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: SaicSpacing.xs),
                                SaicAnimatedProgressBar(
                                  value: sub.percentage / 100,
                                  minHeight: 5,
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .primaryContainer,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
            loading: () => const SaicLoadingView(),
            error: (err, _) => ListView(
              padding: const EdgeInsets.all(SaicSpacing.md),
              children: [
                SaicErrorState(
                  message: err.toString(),
                  retryLabel: l10n.retryButton,
                  onRetry: () => ref.invalidate(studentAttendanceProvider),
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
