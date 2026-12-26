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

String _attendanceStatus(AppLocalizations l10n, String status) {
  return switch (status.toUpperCase()) {
    'PRESENT' => l10n.studentPresent,
    'LATE' => l10n.studentLate,
    'ABSENT' => l10n.studentAbsent,
    'EXCUSED' => l10n.studentExcused,
    _ => status,
  };
}

class StudentAttendanceScreen extends StatefulWidget {
  const StudentAttendanceScreen({super.key});

  @override
  State<StudentAttendanceScreen> createState() =>
      _StudentAttendanceScreenState();
}

class _StudentAttendanceScreenState extends State<StudentAttendanceScreen> {
  late final AsyncDataCubit<CachedResourceResult<StudentAttendanceSummaryDto>>
  _cubit;

  @override
  void initState() {
    super.initState();
    final repo = context.read<AcademicModulesRepository>();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    _cubit = AsyncDataCubit(
      () => repo.fetchStudentAttendanceCached(userId),
      isFromCacheResolver: (r) => r.isFromCache,
      fallbackErrorMessage: 'Unable to load attendance.',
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
      appBar: SaicPageAppBar(title: Text(l10n.attendanceOverviewTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: _cubit.refresh,
          child: BlocBuilder<
            AsyncDataCubit<CachedResourceResult<StudentAttendanceSummaryDto>>,
            AsyncDataState<CachedResourceResult<StudentAttendanceSummaryDto>>
          >(
            bloc: _cubit,
            builder: (context, state) => switch (state) {
              AsyncSuccess<CachedResourceResult<StudentAttendanceSummaryDto>>(
                data: final result,
              ) => () {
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
                                SaicDetailHeading(
                                  icon: Icons.menu_book_outlined,
                                  tone: sub.percentage >= 75
                                      ? SaicTone.success
                                      : SaicTone.warning,
                                  title: '${sub.subjectCode} — ${sub.subjectName}',
                                  subtitle:
                                      '${l10n.studentPresent}: ${sub.present} • ${l10n.studentLate}: ${sub.late}\n${l10n.studentAbsent}: ${sub.absent} • ${l10n.studentExcused}: ${sub.excused}',
                                  trailing: SaicStatusChip(
                                    label: '${sub.percentage}%',
                                    tone: sub.percentage >= 75
                                        ? SaicTone.success
                                        : SaicTone.warning,
                                  ),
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
                  if (summary.recentRecords.isNotEmpty) ...[
                    const SizedBox(height: SaicSpacing.sm),
                    SaicSectionHeader(title: l10n.studentRecentAttendance),
                    const SizedBox(height: SaicSpacing.xs),
                    SaicSurfaceCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final record in summary.recentRecords)
                            Padding(
                              padding: const EdgeInsets.all(SaicSpacing.sm),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${record['subject_code'] ?? record['subjectCode'] ?? ''} — ${record['subject_name'] ?? record['subjectName'] ?? ''}',
                                    style: Theme.of(context).textTheme.titleSmall,
                                  ),
                                  Text('${record['session_date'] ?? record['sessionDate'] ?? ''}'),
                                  SaicStatusChip(
                                    label: _attendanceStatus(l10n, (record['status'] ?? '').toString()),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            }(),
            AsyncFailure<CachedResourceResult<StudentAttendanceSummaryDto>>(
              :final message,
            ) => ListView(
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
