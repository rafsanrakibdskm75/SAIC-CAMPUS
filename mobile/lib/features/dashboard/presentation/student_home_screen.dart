import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_entrance.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../assignments/presentation/student_assignments_screen.dart';
import '../../attendance/presentation/student_attendance_screen.dart';
import '../../authentication/application/auth_controller.dart';
import '../../authentication/data/auth_repository.dart';
import '../../notices/presentation/notices_screen.dart';
import '../../notifications/application/notifications_controller.dart';
import '../../results/presentation/student_results_screen.dart';
import '../../routine/presentation/routine_screen.dart';

final studentOverviewProvider = FutureProvider<StudentAcademicOverviewDto>((
  ref,
) async {
  // Watch user id so switching accounts clears and reloads the profile cleanly.
  ref.watch(authControllerProvider.select((state) => state.user?.id));
  return ref.read(authRepositoryProvider).fetchStudentAcademicOverview();
}, retry: (retryCount, error) => null);

class StudentHomeScreen extends ConsumerWidget {
  const StudentHomeScreen({super.key});

  String _greeting(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l10n.greetingMorning;
    if (hour < 17) return l10n.greetingAfternoon;
    return l10n.greetingEvening;
  }

  String _todayWeekdayEnum() {
    switch (DateTime.now().weekday) {
      case DateTime.saturday:
        return 'SATURDAY';
      case DateTime.sunday:
        return 'SUNDAY';
      case DateTime.monday:
        return 'MONDAY';
      case DateTime.tuesday:
        return 'TUESDAY';
      case DateTime.wednesday:
        return 'WEDNESDAY';
      case DateTime.thursday:
        return 'THURSDAY';
      default:
        return 'FRIDAY';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final overviewAsync = ref.watch(studentOverviewProvider);
    final routineAsync = ref.watch(studentRoutineProvider);
    final attendanceAsync = ref.watch(studentAttendanceProvider);
    final noticesAsync = ref.watch(studentNoticesProvider);
    final assignmentsAsync = ref.watch(studentAssignmentsProvider);
    final resultsAsync = ref.watch(studentResultsProvider);
    final unreadCount = ref.watch(unreadNotificationCountProvider).value ?? 0;
    final scheme = Theme.of(context).colorScheme;
    final todayDay = _todayWeekdayEnum();
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth > 1152
        ? (screenWidth - 1120) / 2 + SaicSpacing.md
        : screenWidth >= 760
        ? SaicSpacing.xl
        : SaicSpacing.md;

    return Scaffold(
      appBar: SaicPortalAppBar(
        title: l10n.studentHomeTitle,
        fullName: authState.user?.fullName,
        unreadNotificationsCount: unreadCount,
        onNotificationsPressed: () => context.push('/student/notifications'),
        onProfilePressed: () => context.go('/student/profile'),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(studentOverviewProvider);
            ref.invalidate(studentRoutineProvider);
            ref.invalidate(studentAttendanceProvider);
            ref.invalidate(studentNoticesProvider);
            ref.invalidate(studentAssignmentsProvider);
            ref.invalidate(studentResultsProvider);
            await ref.read(studentOverviewProvider.future);
          },
          child: ListView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: SaicSpacing.md,
            ),
            children: [
              SaicEntrance(
                child: SaicSurfaceCard(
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
                                Text(
                                  _greeting(l10n),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  authState.user?.fullName ?? '',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: SaicSpacing.xs),
                          SaicStatusChip(
                            label: l10n.verifiedBadge,
                            tone: SaicTone.success,
                            icon: Icons.verified_outlined,
                          ),
                        ],
                      ),
                      const SizedBox(height: SaicSpacing.md),
                      overviewAsync.when(
                        data: (overview) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: SaicSpacing.xs,
                              runSpacing: SaicSpacing.xs,
                              children: [
                                SaicStatusChip(
                                  label:
                                      '${l10n.studentIdLabel}: ${overview.studentIdNumber}',
                                  tone: SaicTone.info,
                                ),
                                if (overview.termName.isNotEmpty)
                                  SaicStatusChip(label: overview.termName),
                              ],
                            ),
                            const SizedBox(height: SaicSpacing.sm),
                            Text(
                              overview.programName,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${overview.departmentName} • ${overview.batchName} (${overview.sectionName})',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                        loading: () => const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: SaicSpacing.xs,
                          ),
                          child: LinearProgressIndicator(),
                        ),
                        error: (err, _) => SaicErrorState(
                          message: err.toString(),
                          retryLabel: l10n.retryButton,
                          onRetry: () =>
                              ref.invalidate(studentOverviewProvider),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: SaicSpacing.md),

              SaicSectionHeader(title: l10n.quickActionsTitle),
              const SizedBox(height: SaicSpacing.xs),
              LayoutBuilder(
                builder: (context, constraints) => GridView.count(
                  crossAxisCount: constraints.maxWidth >= 840 ? 3 : 2,
                  mainAxisSpacing: SaicSpacing.sm,
                  crossAxisSpacing: SaicSpacing.sm,
                  childAspectRatio: constraints.maxWidth >= 840 ? 2.8 : 2.5,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _QuickNavTile(
                      icon: Icons.calendar_today_outlined,
                      label: l10n.routineTabLabel,
                      onTap: () => context.go('/student/routine'),
                    ),
                    _QuickNavTile(
                      icon: Icons.fact_check_outlined,
                      label: l10n.attendanceOverviewTitle,
                      onTap: () => context.push('/student/attendance'),
                    ),
                    _QuickNavTile(
                      icon: Icons.assignment_outlined,
                      label: l10n.assignmentsTitle,
                      onTap: () => context.push('/student/assignments'),
                    ),
                    _QuickNavTile(
                      icon: Icons.grading_outlined,
                      label: l10n.examResultsTitle,
                      onTap: () => context.push('/student/results'),
                    ),
                    _QuickNavTile(
                      icon: Icons.event_available_outlined,
                      label: l10n.examScheduleTitle,
                      onTap: () => context.push('/student/exams'),
                    ),
                    _QuickNavTile(
                      icon: Icons.people_outline,
                      label: l10n.teacherDirectoryTitle,
                      onTap: () => context.push('/student/teachers'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: SaicSpacing.lg),

              // Today's Schedule (live from studentRoutineProvider)
              SaicSectionHeader(
                title: l10n.todayScheduleTitle,
                actionLabel: l10n.routineTabLabel,
                onAction: () => context.go('/student/routine'),
              ),
              const SizedBox(height: SaicSpacing.xs),
              routineAsync.when(
                data: (routineResult) {
                  final todayClasses = routineResult.data
                      .where((e) => e.weekday == todayDay)
                      .toList();
                  if (todayClasses.isEmpty) {
                    return SaicSurfaceCard(
                      onTap: () => context.go('/student/routine'),
                      child: Text(
                        l10n.routineEmptyTitle,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    );
                  }
                  return Column(
                    children: todayClasses
                        .take(3)
                        .map(
                          (c) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: SaicSpacing.xs,
                            ),
                            child: SaicSurfaceCard(
                              onTap: () => context.go('/student/routine'),
                              child: Row(
                                children: [
                                  SaicStatusChip(
                                    label: '${c.startTime}–${c.endTime}',
                                    tone: SaicTone.info,
                                  ),
                                  const SizedBox(width: SaicSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      '${c.subjectCode} • ${c.room}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (err, _) => SaicErrorState(
                  message: err.toString(),
                  retryLabel: l10n.retryButton,
                  onRetry: () => ref.invalidate(studentRoutineProvider),
                ),
              ),
              const SizedBox(height: SaicSpacing.lg),

              SaicSurfaceCard(
                onTap: () => context.push('/student/messages'),
                child: Row(
                  children: [
                    Icon(Icons.chat_bubble_outline, color: scheme.primary),
                    const SizedBox(width: SaicSpacing.sm),
                    Expanded(
                      child: Text(
                        'Campus Messages',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
              const SizedBox(height: SaicSpacing.md),

              // Attendance Overview + Pending Assignments + Results Metrics
              Row(
                children: [
                  Expanded(
                    child: attendanceAsync.when(
                      data: (attResult) {
                        final att = attResult.data;
                        return SaicMetricTile(
                          icon: Icons.fact_check_outlined,
                          label: l10n.attendanceOverviewTitle,
                          value: att.totalSessions > 0
                              ? '${att.percentage}%'
                              : '—',
                          subtitle:
                              '${att.attendedSessions}/${att.totalSessions}',
                          progress: att.totalSessions > 0
                              ? att.percentage / 100
                              : null,
                          onTap: () => context.push('/student/attendance'),
                        );
                      },
                      loading: () => SaicMetricTile(
                        icon: Icons.fact_check_outlined,
                        label: l10n.attendanceOverviewTitle,
                        value: '...',
                      ),
                      error: (err, st) => SaicMetricTile(
                        icon: Icons.fact_check_outlined,
                        label: l10n.attendanceOverviewTitle,
                        value: '—',
                        onTap: () => context.push('/student/attendance'),
                      ),
                    ),
                  ),
                  const SizedBox(width: SaicSpacing.xs),
                  Expanded(
                    child: assignmentsAsync.when(
                      data: (items) {
                        final pendingCount = items
                            .where((a) => a.mySubmission == null)
                            .length;
                        return SaicMetricTile(
                          icon: Icons.assignment_outlined,
                          label: l10n.assignmentsTitle,
                          value: '$pendingCount',
                          subtitle: '${items.length} total',
                          onTap: () => context.push('/student/assignments'),
                        );
                      },
                      loading: () => SaicMetricTile(
                        icon: Icons.assignment_outlined,
                        label: l10n.assignmentsTitle,
                        value: '...',
                      ),
                      error: (err, st) => SaicMetricTile(
                        icon: Icons.assignment_outlined,
                        label: l10n.assignmentsTitle,
                        value: '—',
                        onTap: () => context.push('/student/assignments'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SaicSpacing.xs),
              resultsAsync.when(
                data: (resList) => SaicMetricTile(
                  icon: Icons.grading_outlined,
                  label: l10n.examResultsTitle,
                  value: '${resList.length}',
                  subtitle: resList.isEmpty
                      ? l10n.noResultsPublishedBody
                      : null,
                  onTap: () => context.push('/student/results'),
                ),
                loading: () => const LinearProgressIndicator(minHeight: 2),
                error: (err, _) => SaicErrorState(
                  message: err.toString(),
                  retryLabel: l10n.retryButton,
                  onRetry: () => ref.invalidate(studentResultsProvider),
                ),
              ),
              const SizedBox(height: SaicSpacing.lg),

              // Real Enrolled Subjects from GET /students/me/academic
              SaicSectionHeader(
                title: l10n.enrolledSubjectsTitle,
                actionLabel: l10n.materialsTabLabel,
                onAction: () => context.go('/student/materials'),
              ),
              const SizedBox(height: SaicSpacing.xs),
              overviewAsync.when(
                data: (overview) {
                  if (overview.subjectOfferings.isEmpty) {
                    return SaicSurfaceCard(
                      child: Text(
                        l10n.noEnrolledSubjectsBody,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    );
                  }
                  return Column(
                    children: overview.subjectOfferings
                        .map(
                          (offering) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: SaicSpacing.xs,
                            ),
                            child: SaicSurfaceCard(
                              onTap: () => context.go('/student/materials'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: SaicSpacing.md,
                                vertical: SaicSpacing.sm,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${offering.subjectCode} — ${offering.subjectName}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        if (offering.creditHours > 0)
                                          Text(
                                            '${offering.creditHours} ${l10n.creditHoursShort}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
                loading: () => const SaicLoadingView(),
                error: (err, st) => const SizedBox.shrink(),
              ),
              const SizedBox(height: SaicSpacing.lg),

              // Recent Notices
              SaicSectionHeader(
                title: l10n.recentNoticesTitle,
                actionLabel: l10n.noticesTabLabel,
                onAction: () => context.go('/student/notices'),
              ),
              const SizedBox(height: SaicSpacing.xs),
              noticesAsync.when(
                data: (noticesResult) {
                  final notices = noticesResult.data;
                  return notices.isEmpty
                      ? SaicSurfaceCard(
                          onTap: () => context.go('/student/notices'),
                          child: Text(l10n.noticesEmptyTitle),
                        )
                      : Column(
                          children: notices
                              .take(2)
                              .map(
                                (n) => Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: SaicSpacing.xs,
                                  ),
                                  child: SaicSurfaceCard(
                                    onTap: () => context.go('/student/notices'),
                                    child: Row(
                                      children: [
                                        SaicStatusChip(
                                          label: n.priority,
                                          tone: SaicTone.info,
                                        ),
                                        const SizedBox(width: SaicSpacing.xs),
                                        Expanded(
                                          child: Text(
                                            n.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        );
                },
                loading: () => const LinearProgressIndicator(),
                error: (err, _) => SaicErrorState(
                  message: err.toString(),
                  retryLabel: l10n.retryButton,
                  onRetry: () => ref.invalidate(studentNoticesProvider),
                ),
              ),
            ],
          ),
        ),
      )
      ),
    );
  }
}

class _QuickNavTile extends StatelessWidget {
  const _QuickNavTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SaicSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: SaicSpacing.sm),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(SaicRadius.sm),
            ),
            child: Icon(icon, size: 19, color: scheme.primary),
          ),
          const SizedBox(width: SaicSpacing.xs),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
