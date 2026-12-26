import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/permissions/app_role.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_entrance.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/data/auth_repository.dart';
import '../../blueprint/presentation/teacher_blueprint_screens.dart';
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

  String _greeting(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l10n.greetingMorning;
    if (hour < 17) return l10n.greetingAfternoon;
    return l10n.greetingEvening;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final unreadCount = context.select(
      (NotificationsBloc bloc) => bloc.state.unreadCount,
    );
    final scheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth > 1152
        ? (screenWidth - 1120) / 2 + SaicSpacing.md
        : screenWidth >= 760
        ? SaicSpacing.xl
        : SaicSpacing.md;
    final dockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;
    final canGradeExams =
        user?.permissions.contains(AppPermissions.assignmentGrade) ?? false;

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SaicPortalSliverAppBar(
            title: l10n.teacherHomeTitle,
            tagline: l10n.teacherPortalTagline,
            fullName: user?.fullName,
            unreadNotificationsCount: unreadCount,
            onNotificationsPressed: () =>
                context.push('/teacher/notifications'),
            onProfilePressed: () => context.go('/teacher/profile'),
          ),
        ],
        body: SaicLayeredBody(
          child: SafeArea(
            top: false,
            child: RefreshIndicator(
              onRefresh: () => Future.wait([
                _assignmentsCubit.refresh(),
                _routineCubit.refresh(),
              ]),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  SaicSpacing.md,
                  horizontalPadding,
                  SaicSpacing.lg + dockClearance,
                ),
                children: [
                  BlocBuilder<
                    AsyncDataCubit<TeacherAssignmentsResponseDto>,
                    AsyncDataState<TeacherAssignmentsResponseDto>
                  >(
                    bloc: _assignmentsCubit,
                    builder: (context, assignState) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SaicEntrance(
                          index: 0,
                          child: switch (assignState) {
                            AsyncSuccess<TeacherAssignmentsResponseDto>(
                              :final data,
                            ) => SaicHeroIdentityCard(
                              greeting: '${_greeting(l10n)},',
                              fullName: user?.fullName ?? '',
                              badgeLabel: l10n.verifiedFacultyBadge,
                              leftIcon: Icons.workspace_premium_outlined,
                              leftValue: data.designation.isNotEmpty
                                  ? data.designation
                                  : l10n.teacherHomeTitle,
                              rightIcon: Icons.account_balance_outlined,
                              rightTitle: data.departmentName,
                              onAvatarTap: () => context.go('/teacher/profile'),
                            ),
                            AsyncFailure<TeacherAssignmentsResponseDto>() =>
                              SaicHeroIdentityCard(
                                greeting: '${_greeting(l10n)},',
                                fullName: user?.fullName ?? '',
                                badgeLabel: l10n.verifiedFacultyBadge,
                              ),
                            _ => SaicHeroIdentityCard(
                              greeting: '${_greeting(l10n)},',
                              fullName: user?.fullName ?? '',
                              badgeLabel: l10n.verifiedFacultyBadge,
                              footerWidget: const LinearProgressIndicator(),
                            ),
                          },
                        ),
                        const SizedBox(height: SaicSpacing.lg),
                        switch (assignState) {
                          AsyncSuccess<TeacherAssignmentsResponseDto>(
                            :final data,
                          ) => () {
                            final distinctSectionCount = data.assignments
                                .map((a) => a.sectionId)
                                .toSet()
                                .length;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SaicSectionHeader(
                                  title: l10n.todayTeachingScheduleTitle,
                                  actionLabel: l10n.viewAllLabel,
                                  pillAction: true,
                                  onAction: () =>
                                      context.go('/teacher/routine'),
                                ),
                                const SizedBox(height: SaicSpacing.sm),
                                BlocBuilder<
                                  AsyncDataCubit<List<RoutineEntryDto>>,
                                  AsyncDataState<List<RoutineEntryDto>>
                                >(
                                  bloc: _routineCubit,
                                  builder: (context, rState) => switch (rState) {
                                    AsyncSuccess<List<RoutineEntryDto>>(
                                      data: final routineList,
                                    ) => () {
                                      final today = const [
                                        'MONDAY',
                                        'TUESDAY',
                                        'WEDNESDAY',
                                        'THURSDAY',
                                        'FRIDAY',
                                        'SATURDAY',
                                        'SUNDAY',
                                      ][DateTime.now().weekday - 1];
                                      final entries = routineList
                                          .where(
                                            (e) =>
                                                e.weekday.toUpperCase() ==
                                                today,
                                          )
                                          .toList()
                                        ..sort(
                                          (a, b) => a.startTime.compareTo(
                                            b.startTime,
                                          ),
                                        );
                                      if (entries.isEmpty) {
                                        return SaicSurfaceCard(
                                          onTap: () =>
                                              context.go('/teacher/routine'),
                                          child: Row(
                                    children: [
                                      const SaicIconBadge(
                                        icon: Icons.event_note_outlined,
                                      ),
                                      const SizedBox(width: SaicSpacing.sm),
                                      Expanded(
                                        child: Text(l10n.routineEmptyTitle),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                );
                              }
                              final first = entries.first;
                              final rest = entries.skip(1).take(2).toList();
                              return Column(
                                children: [
                                  SaicFeaturedScheduleCard(
                                    timeLabel: first.startTime,
                                    dayLabel: first.weekday,
                                    title: first.subjectName.isEmpty
                                        ? first.subjectCode
                                        : first.subjectName,
                                    roomLabel: first.room,
                                    metaLabel:
                                        '${first.sectionName} • ${first.startTime}–${first.endTime}',
                                    onTap: () => context.go('/teacher/routine'),
                                  ),
                                  if (rest.isNotEmpty)
                                    const SizedBox(height: SaicSpacing.xs),
                                  ...rest.map(
                                    (e) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: SaicSpacing.xs,
                                      ),
                                      child: SaicSurfaceCard(
                                        onTap: () =>
                                            context.go('/teacher/routine'),
                                        child: Row(
                                          children: [
                                            SaicStatusChip(
                                              label:
                                                  '${e.weekday} ${e.startTime}',
                                              tone: SaicTone.info,
                                            ),
                                            const SizedBox(
                                              width: SaicSpacing.sm,
                                            ),
                                            Expanded(
                                              child: Text(
                                                '${e.subjectCode} • ${e.room} (${e.sectionName})',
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
                            AsyncFailure<List<RoutineEntryDto>>(
                              :final message,
                            ) => SaicErrorState(
                              message: message,
                              retryLabel: l10n.retryButton,
                              onRetry: _routineCubit.load,
                            ),
                            _ => const LinearProgressIndicator(),
                          },
                          ),
                          const SizedBox(height: SaicSpacing.lg),
                          SaicEntrance(
                            index: 1,
                            child: Row(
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
                          ),
                          const SizedBox(height: SaicSpacing.md),
                          SaicSectionHeader(title: l10n.quickActionsTitle),
                          const SizedBox(height: SaicSpacing.sm),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final teacherActions = <Widget>[
                                if (canGradeExams)
                                  SaicQuickActionTile(
                                    icon: Icons.grading_outlined,
                                    label: l10n.enterMarksButton,
                                    onTap: () => context.push('/teacher/exams'),
                                  ),
                                if (user?.permissions.contains(
                                      'resource.manage',
                                    ) ??
                                    false)
                                  SaicQuickActionTile(
                                    icon: Icons.menu_book_outlined,
                                    label: l10n.teacherMaterialsTitle,
                                    onTap: () =>
                                        context.push('/teacher/materials'),
                                  ),
                                if ((user?.permissions.contains(
                                          'assignment.create',
                                        ) ??
                                        false) ||
                                    (user?.permissions.contains(
                                          'assignment.grade',
                                        ) ??
                                        false))
                                  SaicQuickActionTile(
                                    icon: Icons.assignment_outlined,
                                    label: l10n.teacherAssignmentsTitle,
                                    onTap: () =>
                                        context.push('/teacher/assignments'),
                                  ),
                                SaicQuickActionTile(
                                  icon: Icons.chat_bubble_outline,
                                  label: l10n.campusMessagesTitle,
                                  onTap: () =>
                                      context.push('/teacher/messages'),
                                ),
                                SaicQuickActionTile(
                                  icon: Icons.person_add_alt_1_outlined,
                                  label: l10n.guideStudentsTitle,
                                  onTap: () =>
                                      context.push('/teacher/guide-students'),
                                ),
                              ];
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
                                  for (final action in teacherActions)
                                    SizedBox(width: tileWidth, child: action),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: SaicSpacing.lg),
                          SaicSectionHeader(
                            title: l10n.assignedClassesTitle,
                            actionLabel: l10n.classesTabLabel,
                            onAction: () => context.go('/teacher/classes'),
                          ),
                          const SizedBox(height: SaicSpacing.xs),
                          if (data.assignments.isEmpty)
                            SaicSurfaceCard(child: Text(l10n.noClassesAssigned))
                          else
                            ...data.assignments.map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(
                                  bottom: SaicSpacing.xs,
                                ),
                                child: SaicSurfaceCard(
                                  onTap: () => context.go('/teacher/classes'),
                                  child: Row(
                                    children: [
                                      const SaicIconBadge(
                                        icon: Icons.class_outlined,
                                      ),
                                      const SizedBox(width: SaicSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${item.subjectCode} — ${item.subjectName}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                            Text(
                                              [
                                                    if (item
                                                        .batchName
                                                        .isNotEmpty)
                                                      item.batchName,
                                                    item.sectionName,
                                                    item.termName,
                                                  ]
                                                  .where((s) => s.isNotEmpty)
                                                  .join(' • '),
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
                    }(),
                    AsyncFailure<TeacherAssignmentsResponseDto>(
                      :final message,
                    ) => SaicErrorState(
                      message: message,
                      retryLabel: l10n.retryButton,
                      onRetry: _assignmentsCubit.load,
                    ),
                    _ => const SaicLoadingView(),
                  },
                      ],
                    ),
                  ),
                  const SizedBox(height: SaicSpacing.lg),
                  const TeacherBlueprintSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
