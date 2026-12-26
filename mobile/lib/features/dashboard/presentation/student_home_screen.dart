import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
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
    )..loadOverview();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final unreadCount = context.select(
      (NotificationsBloc bloc) => bloc.state.unreadCount,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
        ? SaicPalette.darkHeader
        : SaicPalette.brandNavyDark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: BlocBuilder<StudentHomeCubit, StudentHomeState>(
          bloc: _cubit,
          builder: (context, homeState) {
            final overviewState = homeState.overview;

            final profileCard = SaicEntrance(
              index: 0,
              child: switch (overviewState) {
                AsyncSuccess<StudentAcademicOverviewDto>(
                  data: final overview,
                ) =>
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
              onRefresh: _cubit.loadOverview,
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
                            Positioned.fill(
                              child: ColoredBox(color: headerColor),
                            ),
                            Positioned.fill(
                              child: RepaintBoundary(
                                child: ValueListenableBuilder<double>(
                                  valueListenable: SaicScrollMotion.progress,
                                  builder: (context, progress, _) =>
                                      CustomPaint(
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Semantics(
                                        button: true,
                                        label: l10n.notificationsTooltip,
                                        onTap: () => context.push(
                                          '/student/notifications',
                                        ),
                                        value: unreadCount > 0
                                            ? unreadCount.toString()
                                            : null,
                                        child: ExcludeSemantics(
                                          child: Tooltip(
                                            message: l10n.notificationsTooltip,
                                            child: Material(
                                              color: isDark
                                                  ? SaicSurfaceColors
                                                        .darkContent
                                                  : Colors.white,
                                              shape: const CircleBorder(),
                                              elevation: isDark ? 0 : 2,
                                              shadowColor: Colors.black
                                                  .withValues(alpha: .18),
                                              clipBehavior: Clip.antiAlias,
                                              child: InkWell(
                                                onTap: () => context.push(
                                                  '/student/notifications',
                                                ),
                                                customBorder:
                                                    const CircleBorder(),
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
                                                                  .brandNavyDark,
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
                                SaicSectionHeader(
                                  title: l10n.quickActionsTitle,
                                ),
                                const SizedBox(height: SaicSpacing.sm),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final textScale =
                                        MediaQuery.textScalerOf(context)
                                            .scale(14) /
                                        14;
                                    final columns =
                                        constraints.maxWidth >= 840 * textScale
                                        ? 3
                                        : constraints.maxWidth >=
                                              320 * textScale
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
                                          SizedBox(
                                            width: tileWidth,
                                            child: action,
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
