import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_campus_dashboard_widgets.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_glass_widgets.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/data/auth_repository.dart';
import '../../notifications/application/notifications_bloc.dart';

class TeacherHomeScreen extends StatefulWidget {
  const TeacherHomeScreen({super.key});

  @override
  State<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends State<TeacherHomeScreen> {
  late final AsyncDataCubit<TeacherAssignmentsResponseDto> _assignmentsCubit;
  late final AsyncDataCubit<List<RoutineEntryDto>> _routineCubit;

  @override
  void initState() {
    super.initState();
    final authRepo = context.read<AuthRepository>();
    final modulesRepo = context.read<AcademicModulesRepository>();
    _assignmentsCubit = AsyncDataCubit(
      authRepo.fetchTeacherAssignments,
      fallbackErrorMessage: 'Unable to load assigned classes.',
    );
    _routineCubit = AsyncDataCubit(
      modulesRepo.fetchTeacherRoutine,
      fallbackErrorMessage: 'Unable to load teaching schedule.',
    );
  }

  @override
  void dispose() {
    _assignmentsCubit.close();
    _routineCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final unreadCount = context.select(
      (NotificationsBloc bloc) => bloc.state.unreadCount,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding =
        screenWidth > SaicLayout.pageMaxWidth + SaicSpacing.md * 2
        ? (screenWidth - SaicLayout.pageMaxWidth) / 2 + SaicSpacing.md
        : screenWidth >= 760
        ? SaicSpacing.xl
        : SaicSpacing.md;
    final dockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;
    final pageBg = isDark
        ? SaicSurfaceColors.darkPage
        : SaicSurfaceColors.lightPage;

    final moreTeacherModules = <SaicDashboardQuickItem>[
      SaicDashboardQuickItem(
        label: 'Marks',
        tile: SaicPastelIconTile.emerald(icon: Icons.grading_rounded),
        onTap: () => context.push('/teacher/marks'),
      ),
      SaicDashboardQuickItem(
        label: 'Guide Students',
        tile: SaicPastelIconTile.violet(icon: Icons.groups_rounded),
        onTap: () => context.push('/teacher/guide-students'),
      ),
      SaicDashboardQuickItem(
        label: 'Leave',
        tile: SaicPastelIconTile.amber(icon: Icons.event_busy_rounded),
        onTap: () => context.push('/teacher/leave'),
      ),
      SaicDashboardQuickItem(
        label: 'Messages',
        tile: SaicPastelIconTile.blue(icon: Icons.forum_rounded),
        onTap: () => context.push('/teacher/messages'),
      ),
      SaicDashboardQuickItem(
        label: 'Digital ID',
        tile: SaicPastelIconTile.emerald(icon: Icons.badge_rounded),
        onTap: () => context.push('/teacher/id-card'),
      ),
    ];

    final quickActions = <SaicDashboardQuickItem>[
      SaicDashboardQuickItem(
        label: 'My Classes',
        tile: SaicPastelIconTile.blue(icon: Icons.class_rounded),
        onTap: () => context.go('/teacher/classes'),
      ),
      SaicDashboardQuickItem(
        label: 'Attendance',
        tile: SaicPastelIconTile.emerald(icon: Icons.fact_check_rounded),
        onTap: () => context.push('/teacher/attendance'),
      ),
      SaicDashboardQuickItem(
        label: 'Assignments',
        tile: SaicPastelIconTile.amber(icon: Icons.assignment_rounded),
        onTap: () => context.push('/teacher/assignments'),
      ),
      SaicDashboardQuickItem(
        label: 'Exams',
        tile: SaicPastelIconTile.violet(icon: Icons.event_note_rounded),
        onTap: () => context.push('/teacher/exams'),
      ),
      SaicDashboardQuickItem(
        label: 'Materials',
        tile: SaicPastelIconTile.blue(icon: Icons.menu_book_rounded),
        onTap: () => context.push('/teacher/materials'),
      ),
      SaicDashboardQuickItem(
        label: 'More',
        tile: SaicPastelIconTile.blue(icon: Icons.apps_rounded),
        onTap: () => showSaicDashboardMoreSheet(
          context: context,
          title: 'Faculty Services',
          items: moreTeacherModules,
        ),
      ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: pageBg,
        body: RefreshIndicator(
          onRefresh: () => Future.wait([
            _assignmentsCubit.refresh(),
            _routineCubit.refresh(),
          ]),
          child: BlocBuilder<
            AsyncDataCubit<TeacherAssignmentsResponseDto>,
            AsyncDataState<TeacherAssignmentsResponseDto>
          >(
            bloc: _assignmentsCubit,
            builder: (context, assignState) {
              final loadedAssignments = switch (assignState) {
                AsyncSuccess<TeacherAssignmentsResponseDto>(:final data) =>
                  data,
                _ => null,
              };
              final designationText =
                  (loadedAssignments?.designation.isNotEmpty ?? false)
                  ? loadedAssignments!.designation
                  : (user?.designation?.isNotEmpty ?? false)
                  ? user!.designation!
                  : l10n.teacherHomeTitle;
              final departmentText =
                  loadedAssignments?.departmentName ??
                  user?.departmentName ??
                  '';

              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: SaicCampusHeroHeader(
                      greeting: 'Welcome back,',
                      fullName: user?.fullName ?? '',
                      fallbackName: 'Faculty',
                      pills: [
                        designationText,
                        if (departmentText.isNotEmpty) departmentText,
                      ],
                      quickActions: quickActions,
                      unreadCount: unreadCount,
                      notificationsTooltip: l10n.notificationsTooltip,
                      onNotificationsPressed: () =>
                          context.push('/teacher/notifications'),
                      horizontalPadding: horizontalPadding,
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      SaicSpacing.md,
                      horizontalPadding,
                      SaicSpacing.lg + dockClearance,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        Row(
                          children: [
                            Expanded(
                              child: SaicSectionHeader(
                                title: l10n.todayTeachingScheduleTitle,
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.push('/teacher/routine'),
                              child: Text(
                                '${l10n.viewAllLabel} →',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                          BlocBuilder<
                            AsyncDataCubit<List<RoutineEntryDto>>,
                            AsyncDataState<List<RoutineEntryDto>>
                          >(
                            bloc: _routineCubit,
                            builder: (context, rState) => switch (rState) {
                              AsyncSuccess<List<RoutineEntryDto>>(
                                data: final routineList,
                              ) =>
                                _buildTodaySchedule(
                                  context,
                                  routineList,
                                  l10n,
                                  scheme,
                                  isDark,
                                ),
                              AsyncFailure<List<RoutineEntryDto>>(
                                :final message,
                              ) =>
                                SaicErrorState(
                                  message: message,
                                  retryLabel: l10n.retryButton,
                                  onRetry: _routineCubit.load,
                                ),
                              _ => const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: SaicSpacing.sm,
                                ),
                                child: LinearProgressIndicator(),
                              ),
                            },
                          ),
                          const SizedBox(height: SaicSpacing.lg),
                          switch (assignState) {
                            AsyncSuccess<TeacherAssignmentsResponseDto>(
                              :final data,
                            ) =>
                              _buildAssignedClassesSection(
                                context,
                                data,
                                l10n,
                                scheme,
                                isDark,
                              ),
                            AsyncFailure<TeacherAssignmentsResponseDto>(
                              :final message,
                            ) =>
                              SaicErrorState(
                                message: message,
                                retryLabel: l10n.retryButton,
                                onRetry: _assignmentsCubit.load,
                              ),
                            _ => const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: SaicSpacing.md,
                              ),
                              child: SaicLoadingView(),
                            ),
                          },
                        ]),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
  }

  Widget _buildTodaySchedule(
    BuildContext context,
    List<RoutineEntryDto> routineList,
    AppLocalizations l10n,
    ColorScheme scheme,
    bool isDark,
  ) {
    final today = const [
      'MONDAY',
      'TUESDAY',
      'WEDNESDAY',
      'THURSDAY',
      'FRIDAY',
      'SATURDAY',
      'SUNDAY',
    ][DateTime.now().weekday - 1];
    final entries =
        routineList.where((e) => e.weekday.toUpperCase() == today).toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));

    if (entries.isEmpty) {
      return SaicSurfaceCard(
        onTap: () => context.push('/teacher/routine'),
        child: Row(
          children: [
            SaicPastelIconTile.blue(icon: Icons.event_note_outlined),
            const SizedBox(width: SaicSpacing.sm),
            Expanded(
              child: Text(
                l10n.routineEmptyTitle,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      );
    }

    final first = entries.first;
    final rest = entries.skip(1).take(3).toList();
    return Column(
      children: [
        SaicFeaturedScheduleCard(
          timeLabel: first.startTime,
          dayLabel: first.weekday,
          title: first.subjectName.isEmpty
              ? first.subjectCode
              : first.subjectName,
          roomLabel: first.room,
          metaLabel: '${first.sectionName} • ${first.startTime}–${first.endTime}',
          onTap: () => context.go('/teacher/routine'),
        ),
        if (rest.isNotEmpty) const SizedBox(height: SaicSpacing.xs),
        ...rest.map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
            child: SaicSurfaceCard(
              onTap: () => context.go('/teacher/routine'),
              child: Row(
                children: [
                  SaicPastelIconTile.violet(
                    icon: Icons.schedule_rounded,
                    size: 40,
                    iconSize: 20,
                  ),
                  const SizedBox(width: SaicSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.subjectName.isEmpty ? e.subjectCode : e.subjectName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${e.sectionName} • ${e.room} • ${e.startTime}–${e.endTime}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAssignedClassesSection(
    BuildContext context,
    TeacherAssignmentsResponseDto data,
    AppLocalizations l10n,
    ColorScheme scheme,
    bool isDark,
  ) {
    final distinctSectionCount = data.assignments
        .map((a) => a.sectionId)
        .toSet()
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SaicMetricTile(
                icon: Icons.class_outlined,
                label: l10n.assignedSectionsCountLabel,
                value: '$distinctSectionCount',
                onTap: () => context.go('/teacher/classes'),
              ),
            ),
            const SizedBox(width: SaicSpacing.xs),
            Expanded(
              child: SaicMetricTile(
                icon: Icons.book_outlined,
                label: l10n.assignedSubjectsCountLabel,
                value: '${data.assignments.length}',
                onTap: () => context.go('/teacher/classes'),
              ),
            ),
          ],
        ),
        const SizedBox(height: SaicSpacing.lg),
        SaicSectionHeader(
          title: l10n.assignedClassesTitle,
          actionLabel: l10n.classesTabLabel,
          pillAction: true,
          onAction: () => context.go('/teacher/classes'),
        ),
        const SizedBox(height: SaicSpacing.xs),
        if (data.assignments.isEmpty)
          SaicSurfaceCard(
            child: Text(l10n.noClassesAssigned),
          )
        else
          ...data.assignments.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
              child: SaicSurfaceCard(
                onTap: () => context.go('/teacher/classes'),
                child: Row(
                  children: [
                    SaicPastelIconTile.blue(
                      icon: Icons.class_outlined,
                      size: 40,
                      iconSize: 20,
                    ),
                    const SizedBox(width: SaicSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.subjectCode} — ${item.subjectName}',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            [
                              if (item.batchName.isNotEmpty) item.batchName,
                              item.sectionName,
                              item.termName,
                            ].where((s) => s.isNotEmpty).join(' • '),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

