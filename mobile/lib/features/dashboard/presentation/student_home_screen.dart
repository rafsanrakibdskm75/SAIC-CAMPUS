import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_entrance.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/data/auth_repository.dart';
import '../../notifications/application/notifications_bloc.dart';
import '../application/student_home_cubit.dart';

class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  late final StudentHomeCubit _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = StudentHomeCubit(
      authRepository: context.read<AuthRepository>(),
      modulesRepository: context.read<AcademicModulesRepository>(),
      userId: context.read<AuthBloc>().state.user?.id ?? '',
    )..loadAll();
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }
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
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final unreadCount = context.select(
      (NotificationsBloc bloc) => bloc.state.unreadCount,
    );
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
    final avatarUrl = user?.avatarUrl;
    final greeting = _greeting(l10n);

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
        body: BlocBuilder<StudentHomeCubit, StudentHomeState>(
          bloc: _cubit,
          builder: (context, homeState) {
            final overviewState = homeState.overview;
            final routineState = homeState.routine;
            final attendanceState = homeState.attendance;
            final noticesState = homeState.notices;
            final assignmentsState = homeState.assignments;
            final resultsState = homeState.results;

            final profileCard = SaicEntrance(
              index: 0,
              child: switch (overviewState) {
                AsyncSuccess<StudentAcademicOverviewDto>(data: final overview) =>
                  SaicHeroIdentityCard(
                    greeting: greeting,
                    fullName: user?.fullName ?? '',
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
                AsyncFailure<StudentAcademicOverviewDto>(:final message) =>
                  SaicHeroIdentityCard(
                    greeting: greeting,
                    fullName: user?.fullName ?? '',
                    badgeLabel: l10n.verifiedBadge,
                    avatarUrl: avatarUrl,
                    avatarTooltip: l10n.profileTabLabel,
                    embeddedInHeader: true,
                    onAvatarTap: openProfileDrawer,
                    footerWidget: SaicErrorState(
                      message: message,
                      retryLabel: l10n.retryButton,
                      onRetry: () => _cubit.loadOverview(),
                    ),
                  ),
                _ => SaicHeroIdentityCard(
                  greeting: greeting,
                  fullName: user?.fullName ?? '',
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
              },
            );

            return RefreshIndicator(
              onRefresh: _cubit.refresh,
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
                      if (routineState.valueOrNull?.isFromCache == true) ...[
                        SaicOfflineBanner(message: l10n.offlineCachedBanner),
                        const SizedBox(height: SaicSpacing.xs),
                      ],
                      switch (routineState) {
                        AsyncSuccess<CachedResourceResult<List<RoutineEntryDto>>>(
                          data: final routineResult,
                        ) => () {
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
                        }(),
                        AsyncFailure<CachedResourceResult<List<RoutineEntryDto>>>(
                          :final message,
                        ) => SaicErrorState(
                          message: message,
                          retryLabel: l10n.retryButton,
                          onRetry: () => _cubit.loadRoutine(),
                        ),
                        _ => const LinearProgressIndicator(),
                      },
                      const SizedBox(height: SaicSpacing.lg),

                      switch (assignmentsState) {
                        AsyncSuccess<List<StudentAssignmentDto>>(
                          data: final items,
                        ) => () {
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
                        }(),
                        _ => const SizedBox.shrink(),
                      },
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
                      if (attendanceState.valueOrNull?.isFromCache == true) ...[
                        SaicOfflineBanner(message: l10n.offlineCachedBanner),
                        const SizedBox(height: SaicSpacing.xs),
                      ],
                      if (attendanceState.valueOrNull != null &&
                          attendanceState.valueOrNull!.data.totalSessions > 0 &&
                          attendanceState.valueOrNull!.data.percentage < 75) ...[
                        SaicOfflineBanner(
                          message: l10n.homeAttendanceWarning,
                          retryLabel: l10n.viewAllLabel,
                          onRetry: () => context.push('/student/attendance'),
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: switch (attendanceState) {
                              AsyncSuccess<CachedResourceResult<StudentAttendanceSummaryDto>>(
                                data: final attResult,
                              ) => SaicMetricTile(
                                icon: Icons.fact_check_outlined,
                                label: l10n.attendanceOverviewTitle,
                                value: attResult.data.totalSessions > 0
                                    ? '${attResult.data.percentage}%'
                                    : '—',
                                subtitle:
                                    '${attResult.data.attendedSessions}/${attResult.data.totalSessions}',
                                progress: attResult.data.totalSessions > 0
                                    ? attResult.data.percentage / 100
                                    : null,
                                onTap: () =>
                                    context.push('/student/attendance'),
                              ),
                              AsyncFailure<CachedResourceResult<StudentAttendanceSummaryDto>>() =>
                                SaicMetricTile(
                                  icon: Icons.fact_check_outlined,
                                  label: l10n.attendanceOverviewTitle,
                                  value: '—',
                                  onTap: () =>
                                      context.push('/student/attendance'),
                                ),
                              _ => SaicMetricTile(
                                icon: Icons.fact_check_outlined,
                                label: l10n.attendanceOverviewTitle,
                                value: '...',
                              ),
                            },
                          ),
                          const SizedBox(width: SaicSpacing.xs),
                          Expanded(
                            child: switch (assignmentsState) {
                              AsyncSuccess<List<StudentAssignmentDto>>(
                                data: final items,
                              ) => SaicMetricTile(
                                icon: Icons.assignment_outlined,
                                label: l10n.assignmentsTitle,
                                value:
                                    '${items.where((a) => a.mySubmission == null).length}',
                                subtitle: '${items.length} total',
                                onTap: () =>
                                    context.push('/student/assignments'),
                              ),
                              AsyncFailure<List<StudentAssignmentDto>>() =>
                                SaicMetricTile(
                                  icon: Icons.assignment_outlined,
                                  label: l10n.assignmentsTitle,
                                  value: '—',
                                  onTap: () =>
                                      context.push('/student/assignments'),
                                ),
                              _ => SaicMetricTile(
                                icon: Icons.assignment_outlined,
                                label: l10n.assignmentsTitle,
                                value: '...',
                              ),
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      switch (resultsState) {
                        AsyncSuccess<List<StudentExamResultDto>>(
                          data: final resList,
                        ) => SaicMetricTile(
                          icon: Icons.grading_outlined,
                          label: l10n.examResultsTitle,
                          value: '${resList.length}',
                          subtitle: resList.isEmpty
                              ? l10n.noResultsPublishedBody
                              : null,
                          onTap: () => context.push('/student/results'),
                        ),
                        AsyncFailure<List<StudentExamResultDto>>(
                          :final message,
                        ) => SaicErrorState(
                          message: message,
                          retryLabel: l10n.retryButton,
                          onRetry: () => _cubit.loadResults(),
                        ),
                        _ => const LinearProgressIndicator(minHeight: 2),
                      },
                      const SizedBox(height: SaicSpacing.lg),

                      // Real Enrolled Subjects from GET /students/me/academic
                      SaicSectionHeader(
                        title: l10n.enrolledSubjectsTitle,
                        actionLabel: l10n.materialsTabLabel,
                        onAction: () => context.go('/student/materials'),
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      switch (overviewState) {
                        AsyncSuccess<StudentAcademicOverviewDto>(
                          data: final overview,
                        ) => () {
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
                        }(),
                        AsyncFailure<StudentAcademicOverviewDto>() =>
                          const SizedBox.shrink(),
                        _ => const SaicLoadingView(),
                      },
                      const SizedBox(height: SaicSpacing.lg),

                      // Recent Notices
                      SaicSectionHeader(
                        title: l10n.recentNoticesTitle,
                        actionLabel: l10n.noticesTabLabel,
                        onAction: () => context.go('/student/notices'),
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      switch (noticesState) {
                        AsyncSuccess<CachedResourceResult<List<NoticeDto>>>(
                          data: final noticesResult,
                        ) => () {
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
                        }(),
                        AsyncFailure<CachedResourceResult<List<NoticeDto>>>(
                          :final message,
                        ) => SaicErrorState(
                          message: message,
                          retryLabel: l10n.retryButton,
                          onRetry: () => _cubit.loadNotices(),
                        ),
                        _ => const LinearProgressIndicator(),
                      },
                      const SizedBox(height: SaicSpacing.lg),

                      // Campus Services (Fees, Library, Transport, Requests)
                      SaicSectionHeader(title: l10n.campusServicesTitle),
                      const SizedBox(height: SaicSpacing.sm),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final textScale =
                              MediaQuery.textScalerOf(context).scale(14) / 14;
                          final columns =
                              constraints.maxWidth < 320 || textScale >= 1.65
                              ? 1
                              : (constraints.maxWidth >= 720 ? 4 : 2);
                          final itemWidth =
                              (constraints.maxWidth -
                                  SaicSpacing.sm * (columns - 1)) /
                              columns;
                          final services = <({
                            IconData icon,
                            String label,
                            String route,
                          })>[
                            (
                              icon: Icons.account_balance_wallet_outlined,
                              label: l10n.servicesFees,
                              route: '/student/fees',
                            ),
                            (
                              icon: Icons.local_library_outlined,
                              label: l10n.servicesLibrary,
                              route: '/student/library',
                            ),
                            (
                              icon: Icons.directions_bus_outlined,
                              label: l10n.servicesTransport,
                              route: '/student/transport',
                            ),
                            (
                              icon: Icons.event_note_outlined,
                              label: l10n.servicesRequests,
                              route: '/student/requests',
                            ),
                          ];
                          return Wrap(
                            spacing: SaicSpacing.sm,
                            runSpacing: SaicSpacing.sm,
                            children: [
                              for (final svc in services)
                                SizedBox(
                                  width: itemWidth,
                                  child: SaicSurfaceCard(
                                    onTap: () => context.push(svc.route),
                                    padding: const EdgeInsets.all(
                                      SaicSpacing.sm,
                                    ),
                                    child: Row(
                                      children: [
                                        SaicIconBadge(
                                          icon: svc.icon,
                                          size: 38,
                                          iconSize: 20,
                                        ),
                                        const SizedBox(width: SaicSpacing.sm),
                                        Expanded(
                                          child: Text(
                                            svc.label,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  ),
);
  }
}
