import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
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

class StudentHomeScreen extends ConsumerStatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  ConsumerState<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends ConsumerState<StudentHomeScreen> {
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
  Widget build(BuildContext context) {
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final todayDay = _todayWeekdayEnum();
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding =
        screenWidth > SaicLayout.pageMaxWidth + SaicSpacing.md * 2
        ? (screenWidth - SaicLayout.pageMaxWidth) / 2 + SaicSpacing.md
        : screenWidth >= 760
        ? SaicSpacing.xl
        : SaicSpacing.md;
    final dockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;
    final openProfileDrawer = RoleShellScope.maybeOf(context)
        ?.openProfileDrawer;
    final avatarUrl = authState.user?.avatarUrl;
    final greeting = _greeting(l10n);

    final profileCard = SaicEntrance(
      index: 0,
      child: overviewAsync.when(
        data: (overview) => SaicHeroIdentityCard(
          greeting: greeting,
          fullName: authState.user?.fullName ?? '',
          badgeLabel: l10n.verifiedBadge,
          avatarUrl: avatarUrl,
          avatarTooltip: l10n.profileTabLabel,
          embeddedInHeader: true,
          leftIcon: Icons.badge_outlined,
          leftCaption: l10n.studentIdLabel,
          leftValue: overview.studentIdNumber,
          rightIcon: Icons.school_outlined,
          rightTitle: overview.programName,
          rightSubtitle:
              '${overview.departmentName} • ${overview.batchName} (${overview.sectionName})',
          onAvatarTap: openProfileDrawer,
        ),
        loading: () => SaicHeroIdentityCard(
          greeting: greeting,
          fullName: authState.user?.fullName ?? '',
          badgeLabel: l10n.verifiedBadge,
          avatarUrl: avatarUrl,
          avatarTooltip: l10n.profileTabLabel,
          embeddedInHeader: true,
          onAvatarTap: openProfileDrawer,
          footerWidget: const Padding(
            padding: EdgeInsets.symmetric(vertical: SaicSpacing.xs),
            child: LinearProgressIndicator(),
          ),
        ),
        error: (err, _) => SaicHeroIdentityCard(
          greeting: greeting,
          fullName: authState.user?.fullName ?? '',
          badgeLabel: l10n.verifiedBadge,
          avatarUrl: avatarUrl,
          avatarTooltip: l10n.profileTabLabel,
          embeddedInHeader: true,
          onAvatarTap: openProfileDrawer,
          footerWidget: SaicErrorState(
            message: err.toString(),
            retryLabel: l10n.retryButton,
            onRetry: () => ref.invalidate(studentOverviewProvider),
          ),
        ),
      ),
    );

    final actions = <Widget>[
      SaicQuickActionTile(
        icon: Icons.calendar_today_outlined,
        label: l10n.routineTabLabel,
        subtitle: l10n.quickRoutineSubtitle,
        onTap: () => context.go('/student/routine'),
      ),
      SaicQuickActionTile(
        icon: Icons.bar_chart_rounded,
        label: l10n.attendanceOverviewTitle,
        subtitle: l10n.quickAttendanceSubtitle,
        onTap: () => context.push('/student/attendance'),
      ),
      SaicQuickActionTile(
        icon: Icons.assignment_turned_in_outlined,
        label: l10n.assignmentsTitle,
        subtitle: l10n.quickAssignmentsSubtitle,
        onTap: () => context.push('/student/assignments'),
      ),
      SaicQuickActionTile(
        icon: Icons.description_outlined,
        label: l10n.examResultsTitle,
        subtitle: l10n.quickResultsSubtitle,
        onTap: () => context.push('/student/results'),
      ),
      SaicQuickActionTile(
        icon: Icons.event_available_outlined,
        label: l10n.examScheduleTitle,
        subtitle: l10n.quickExamsSubtitle,
        onTap: () => context.push('/student/exams'),
      ),
      SaicQuickActionTile(
        icon: Icons.groups_outlined,
        label: l10n.teacherDirectoryTitle,
        subtitle: l10n.quickTeachersSubtitle,
        onTap: () => context.push('/student/teachers'),
      ),
    ];

    final headerColor = isDark
        ? SaicPalette.darkGreenHeader
        : SaicPalette.brandGreenDark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(studentOverviewProvider);
            ref.invalidate(studentRoutineProvider);
            ref.invalidate(studentAttendanceProvider);
            ref.invalidate(studentNoticesProvider);
            ref.invalidate(studentAssignmentsProvider);
            ref.invalidate(studentResultsProvider);
            await ref.read(studentOverviewProvider.future);
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: SaicScrollMotion.handle,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(32),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(child: ColoredBox(color: headerColor)),
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: ValueListenableBuilder<double>(
                              valueListenable: SaicScrollMotion.progress,
                              builder: (context, progress, _) => CustomPaint(
                                painter: SaicHeaderVectorPainter(
                                  progress: progress,
                                  dark: isDark,
                                  surfaceColor: Colors.transparent,
                                  showSurfaceNotch: false,
                                  useGreenDarkPalette: true,
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                        SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              SaicSpacing.xs,
                              horizontalPadding,
                              SaicSpacing.lg,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Semantics(
                                    button: true,
                                    label: l10n.notificationsTooltip,
                                    onTap: () =>
                                        context.push('/student/notifications'),
                                    value: unreadCount > 0
                                        ? unreadCount.toString()
                                        : null,
                                    child: ExcludeSemantics(
                                      child: Tooltip(
                                        message: l10n.notificationsTooltip,
                                        child: Material(
                                          color: isDark
                                              ? SaicSurfaceColors.darkContent
                                              : Colors.white,
                                          shape: const CircleBorder(),
                                          elevation: isDark ? 0 : 2,
                                          shadowColor: Colors.black.withValues(
                                            alpha: .18,
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: () => context.push(
                                              '/student/notifications',
                                            ),
                                            customBorder: const CircleBorder(),
                                            child: SizedBox(
                                              width: 44,
                                              height: 44,
                                              child: Center(
                                                child: SaicAnimatedBadge(
                                                  count: unreadCount,
                                                  child: Icon(
                                                    Icons
                                                        .notifications_none_rounded,
                                                    size: 22,
                                                    color: isDark
                                                        ? Colors.white
                                                        : SaicPalette
                                                              .brandGreenDark,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: SaicSpacing.xs),
                                profileCard,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    SaicSpacing.lg,
                    horizontalPadding,
                    SaicSpacing.lg + dockClearance,
                  ),
                  sliver: SliverList.list(
                    children: [
                      SaicEntrance(
                        index: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SaicSectionHeader(title: l10n.quickActionsTitle),
                            const SizedBox(height: SaicSpacing.sm),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final textScale =
                                    MediaQuery.textScalerOf(context).scale(14) /
                                    14;
                                final columns =
                                    constraints.maxWidth >= 840 * textScale
                                    ? 3
                                    : constraints.maxWidth >= 320 * textScale
                                    ? 2
                                    : 1;
                                final tileWidth =
                                    (constraints.maxWidth -
                                        SaicSpacing.sm * (columns - 1)) /
                                    columns;
                                return Wrap(
                                  spacing: SaicSpacing.sm,
                                  runSpacing: SaicSpacing.sm,
                                  children: [
                                    for (final action in actions)
                                      SizedBox(width: tileWidth, child: action),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.lg),

                      // Today's Schedule (live from studentRoutineProvider)
                      SaicSectionHeader(
                        title: l10n.todayScheduleTitle,
                        actionLabel: l10n.viewAllLabel,
                        pillAction: true,
                        onAction: () => context.go('/student/routine'),
                      ),
                      const SizedBox(height: SaicSpacing.sm),
                      if (routineAsync.value?.isFromCache == true) ...[
                        Text(
                          l10n.offlineCachedBanner,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                      ],
                      routineAsync.when(
                        data: (routineResult) {
                          final todayClasses = routineResult.data
                              .where((e) => e.weekday == todayDay)
                              .toList();
                          if (todayClasses.isEmpty) {
                            return SaicSurfaceCard(
                              onTap: () => context.go('/student/routine'),
                              child: Row(
                                children: [
                                  const SaicIconBadge(
                                    icon: Icons.event_note_outlined,
                                  ),
                                  const SizedBox(width: SaicSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      l10n.routineEmptyTitle,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            );
                          }
                          final featured = todayClasses.first;
                          final rest = todayClasses.skip(1).take(2).toList();
                          return Column(
                            children: [
                              SaicFeaturedScheduleCard(
                                timeLabel: featured.startTime,
                                dayLabel: l10n.todayButtonLabel,
                                title: featured.subjectName.isEmpty
                                    ? featured.subjectCode
                                    : featured.subjectName,
                                roomLabel: featured.room,
                                metaLabel:
                                    '${featured.startTime}–${featured.endTime}'
                                    '${featured.teacherName.isNotEmpty ? ' • ${featured.teacherName}' : ''}',
                                onTap: () => context.go('/student/routine'),
                              ),
                              if (rest.isNotEmpty)
                                const SizedBox(height: SaicSpacing.sm),
                              ...rest.map(
                                (c) => Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: SaicSpacing.xs,
                                  ),
                                  child: SaicSurfaceCard(
                                    padding: EdgeInsets.zero,
                                    child: ExpansionTile(
                                      tilePadding: const EdgeInsets.symmetric(
                                        horizontal: SaicSpacing.md,
                                      ),
                                      childrenPadding:
                                          const EdgeInsets.fromLTRB(
                                            SaicSpacing.md,
                                            0,
                                            SaicSpacing.md,
                                            SaicSpacing.sm,
                                          ),
                                      leading: SaicStatusChip(
                                        label: '${c.startTime}–${c.endTime}',
                                        tone: SaicTone.info,
                                      ),
                                      title: Text(
                                        c.subjectName.isEmpty
                                            ? c.subjectCode
                                            : c.subjectName,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      subtitle: Text(
                                        '${c.subjectCode} • ${c.room}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      children: [
                                        if (c.teacherName.isNotEmpty)
                                          ListTile(
                                            dense: true,
                                            leading: const Icon(
                                              Icons.person_outline_rounded,
                                            ),
                                            title: Text(c.teacherName),
                                          ),
                                        ListTile(
                                          dense: true,
                                          leading: const Icon(
                                            Icons.meeting_room_outlined,
                                          ),
                                          title: Text(c.room),
                                          subtitle: Text(c.sectionName),
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton.icon(
                                            onPressed: () =>
                                                context.go('/student/routine'),
                                            icon: const Icon(
                                              Icons.open_in_new_rounded,
                                              size: 18,
                                            ),
                                            label: Text(l10n.routineTabLabel),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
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

                      assignmentsAsync.when(
                        data: (items) {
                          final pending =
                              items.where((item) {
                                final due = DateTime.tryParse(item.dueAtUtc);
                                return item.mySubmission == null &&
                                    due != null &&
                                    !due.isBefore(DateTime.now());
                              }).toList()..sort(
                                (a, b) => a.dueAtUtc.compareTo(b.dueAtUtc),
                              );
                          if (pending.isEmpty) return const SizedBox.shrink();
                          final next = pending.first;
                          final due = DateTime.tryParse(next.dueAtUtc)
                              ?.toLocal();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SaicSectionHeader(
                                title: l10n.studentUpcomingWork,
                                actionLabel: l10n.viewAllLabel,
                                onAction: () =>
                                    context.push('/student/assignments'),
                              ),
                              const SizedBox(height: SaicSpacing.xs),
                              SaicSurfaceCard(
                                onTap: () =>
                                    context.push('/student/assignments'),
                                child: SaicDetailHeading(
                                  icon: Icons.assignment_outlined,
                                  title: next.title,
                                  subtitle:
                                      '${next.subjectCode}${due == null ? '' : ' • ${l10n.studentDueLabel}: ${MaterialLocalizations.of(context).formatMediumDate(due)}'}',
                                ),
                              ),
                              const SizedBox(height: SaicSpacing.md),
                            ],
                          );
                        },
                        loading: () => const SizedBox.shrink(),
                        error: (_, _) => const SizedBox.shrink(),
                      ),
                      SaicSurfaceCard(
                        onTap: () => context.push('/student/messages'),
                        child: Row(
                          children: [
                            const SaicIconBadge(
                              icon: Icons.chat_bubble_outline,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Text(
                                'Campus Messages',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.md),

                      // Attendance Overview + Pending Assignments + Results Metrics
                      if (attendanceAsync.value?.isFromCache == true) ...[
                        Text(
                          l10n.offlineCachedBanner,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                      ],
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
                                  onTap: () =>
                                      context.push('/student/attendance'),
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
                                onTap: () =>
                                    context.push('/student/attendance'),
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
                                  onTap: () =>
                                      context.push('/student/assignments'),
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
                                onTap: () =>
                                    context.push('/student/assignments'),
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
                        loading: () =>
                            const LinearProgressIndicator(minHeight: 2),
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
                                      onTap: () =>
                                          context.go('/student/materials'),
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
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                                if (offering.creditHours > 0)
                                                  Text(
                                                    '${offering.creditHours} ${l10n.creditHoursShort}',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: scheme
                                                              .onSurfaceVariant,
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
                                            onTap: () =>
                                                context.go('/student/notices'),
                                            child: Row(
                                              children: [
                                                SaicStatusChip(
                                                  label: n.priority,
                                                  tone: SaicTone.info,
                                                ),
                                                const SizedBox(
                                                  width: SaicSpacing.xs,
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    n.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
