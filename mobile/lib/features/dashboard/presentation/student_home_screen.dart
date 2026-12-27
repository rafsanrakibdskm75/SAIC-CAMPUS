import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_campus_dashboard_widgets.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_entrance.dart';
import '../../../core/widgets/saic_glass_widgets.dart';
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

  String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'SC';
    if (words.length == 1) return words.first[0].toUpperCase();
    return '${words.first[0]}${words.last[0]}'.toUpperCase();
  }

  String _computeCgpa(AsyncDataState<List<StudentExamResultDto>> resultsState) {
    final results = resultsState.valueOrNull;
    if (results == null || results.isEmpty) return '--';
    final graded = results.where((r) => r.gradePoint != null).toList();
    if (graded.isEmpty) return '--';
    final sum = graded.fold<double>(
      0,
      (acc, item) => acc + (item.gradePoint?.toDouble() ?? 0),
    );
    return (sum / graded.length).toStringAsFixed(2);
  }

  String _computeAttendance(
    AsyncDataState<CachedResourceResult<StudentAttendanceSummaryDto>>
    attendanceState,
  ) {
    final summary = attendanceState.valueOrNull?.data;
    if (summary == null) return '--';
    return '${summary.percentage}%';
  }

  String _latestNoticeTitle(
    AsyncDataState<CachedResourceResult<List<NoticeDto>>> noticesState,
  ) {
    return switch (noticesState) {
      AsyncSuccess<CachedResourceResult<List<NoticeDto>>>(data: final cached) =>
        cached.data.isNotEmpty ? cached.data.first.title : 'No recent notices',
      AsyncFailure<CachedResourceResult<List<NoticeDto>>>() =>
        'No recent notices',
      _ => 'Midterm Exam Schedule & Updates',
    };
  }

  void _openMoreSheet(BuildContext context, AppLocalizations l10n) {
    showSaicDashboardMoreSheet(
      context: context,
      title: 'More Services',
      items: [
        SaicDashboardQuickItem(
          label: l10n.attendanceOverviewTitle,
          tile: SaicPastelIconTile.blue(icon: Icons.bar_chart_rounded),
          onTap: () => context.push('/student/attendance'),
        ),
        SaicDashboardQuickItem(
          label: l10n.assignmentsTitle,
          tile: SaicPastelIconTile.emerald(
            icon: Icons.assignment_turned_in_rounded,
          ),
          onTap: () => context.push('/student/assignments'),
        ),
        SaicDashboardQuickItem(
          label: l10n.teacherDirectoryTitle,
          tile: SaicPastelIconTile.violet(icon: Icons.groups_rounded),
          onTap: () => context.push('/student/teachers'),
        ),
        SaicDashboardQuickItem(
          label: 'Library',
          tile: SaicPastelIconTile.amber(icon: Icons.local_library_rounded),
          onTap: () => context.push('/student/library'),
        ),
        SaicDashboardQuickItem(
          label: 'Transport',
          tile: SaicPastelIconTile.emerald(icon: Icons.directions_bus_rounded),
          onTap: () => context.push('/student/transport'),
        ),
        SaicDashboardQuickItem(
          label: 'Requests',
          tile: SaicPastelIconTile.blue(icon: Icons.request_page_rounded),
          onTap: () => context.push('/student/requests'),
        ),
        SaicDashboardQuickItem(
          label: 'Messages',
          tile: SaicPastelIconTile.violet(
            icon: Icons.chat_bubble_outline_rounded,
          ),
          onTap: () => context.push('/student/messages'),
        ),
        SaicDashboardQuickItem(
          label: 'Digital ID',
          tile: SaicPastelIconTile.amber(icon: Icons.badge_rounded),
          onTap: () => context.push('/student/id-card'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final unreadCount = context.select(
      (NotificationsBloc bloc) => bloc.state.unreadCount,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark
        ? SaicSurfaceColors.darkPage
        : SaicSurfaceColors.lightPage;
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

    final quickActions = <SaicDashboardQuickItem>[
      SaicDashboardQuickItem(
        label: 'My Courses',
        tile: SaicPastelIconTile.blue(icon: Icons.school_rounded),
        onTap: () => context.go('/student/materials'),
      ),
      SaicDashboardQuickItem(
        label: 'Class Schedule',
        tile: SaicPastelIconTile.emerald(icon: Icons.calendar_month_rounded),
        onTap: () => context.push('/student/routine'),
      ),
      SaicDashboardQuickItem(
        label: 'Exam Info',
        tile: SaicPastelIconTile.violet(icon: Icons.description_rounded),
        onTap: () => context.push('/student/exams'),
      ),
      SaicDashboardQuickItem(
        label: 'Results',
        tile: SaicPastelIconTile.amber(icon: Icons.emoji_events_rounded),
        onTap: () => context.push('/student/results'),
      ),
      SaicDashboardQuickItem(
        label: 'Payments',
        tile: SaicPastelIconTile.emerald(
          icon: Icons.account_balance_wallet_rounded,
        ),
        onTap: () => context.push('/student/fees'),
      ),
      SaicDashboardQuickItem(
        label: 'More',
        tile: SaicPastelIconTile.blue(icon: Icons.apps_rounded),
        onTap: () => _openMoreSheet(context, l10n),
      ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: pageBg,
        body: BlocBuilder<StudentHomeCubit, StudentHomeState>(
          bloc: _cubit,
          builder: (context, homeState) {
            final overview = homeState.overview.valueOrNull;
            final studentId =
                overview?.verifiedStudentIdNumber ??
                overview?.studentIdNumber ??
                user?.studentIdNumber ??
                user?.uniqueId ??
                '--';
            final fullName = user?.fullName ?? '';
            final isVerified = user?.isVerified ?? false;
            final programDept = overview != null
                ? '${overview.programName} • ${overview.departmentName}'
                : (user?.departmentName ?? 'SAIC Student');
            final latestNoticeTitle = _latestNoticeTitle(homeState.notices);
            final cgpaText = _computeCgpa(homeState.results);
            final attendanceText = _computeAttendance(homeState.attendance);

            return RefreshIndicator(
              onRefresh: _cubit.refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: SaicCampusHeroHeader(
                      greeting: 'Welcome back,',
                      fullName: fullName,
                      fallbackName: 'Student',
                      isVerified: isVerified,
                      pills: ['${l10n.studentIdLabel}: $studentId'],
                      tagline: 'Keep going, achieve more! ✨',
                      quickActions: quickActions,
                      unreadCount: unreadCount,
                      notificationsTooltip: l10n.notificationsTooltip,
                      onNotificationsPressed: () =>
                          context.push('/student/notifications'),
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
                    sliver: SliverList.list(
                      children: [
                        // Latest Notice Strip
                        SaicEntrance(
                          index: 1,
                          child: _LatestNoticeStrip(
                            title: latestNoticeTitle,
                            isDark: isDark,
                            onTap: () => context.go('/student/notices'),
                          ),
                        ),
                        const SizedBox(height: SaicSpacing.md),
                        // Bottom 2-Column Row
                        SaicEntrance(
                          index: 2,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final studentCard = _StudentMiniIdentityCard(
                                fullName: fullName.isNotEmpty
                                    ? fullName
                                    : 'Student',
                                subtitle: programDept,
                                initials: _initials(fullName),
                                avatarUrl: user?.avatarUrl,
                                isVerified: isVerified,
                                verifiedLabel: l10n.verifiedBadge,
                                isDark: isDark,
                                onTap:
                                    openProfileDrawer ??
                                    () => context.push('/student/id-card'),
                              );
                              final overviewCard = _AcademicOverviewCard(
                                cgpa: cgpaText,
                                attendance: attendanceText,
                                isDark: isDark,
                                onTap: () => context.push('/student/results'),
                              );

                              final scale =
                                  MediaQuery.textScalerOf(context).scale(14) /
                                  14;
                              if (constraints.maxWidth < 330 * scale) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    studentCard,
                                    const SizedBox(height: SaicSpacing.sm),
                                    overviewCard,
                                  ],
                                );
                              }
                              return IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(child: studentCard),
                                    const SizedBox(width: SaicSpacing.sm),
                                    Expanded(child: overviewCard),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LatestNoticeStrip extends StatelessWidget {
  const _LatestNoticeStrip({
    required this.title,
    required this.isDark,
    required this.onTap,
  });

  final String title;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isDark
        ? SaicSurfaceColors.darkElevated
        : const Color(0xFFEBF3FF);
    final border = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFD5E5FF);

    return SaicPressable(
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: SaicSpacing.md,
              vertical: SaicSpacing.sm,
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: SaicPalette.skyPrimary.withValues(
                      alpha: isDark ? 0.22 : 0.14,
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.campaign_rounded,
                    color: SaicPalette.skyPrimary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: SaicSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: SaicPalette.skyPrimary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Latest Notice',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: SaicPalette.skyPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: SaicSpacing.xs),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'View All →',
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: SaicPalette.skyPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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

class _StudentMiniIdentityCard extends StatelessWidget {
  const _StudentMiniIdentityCard({
    required this.fullName,
    required this.subtitle,
    required this.initials,
    required this.avatarUrl,
    required this.isVerified,
    required this.verifiedLabel,
    required this.isDark,
    required this.onTap,
  });

  final String fullName;
  final String subtitle;
  final String initials;
  final String? avatarUrl;
  final bool isVerified;
  final String verifiedLabel;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = isDark ? SaicSurfaceColors.darkContent : Colors.white;
    final border = isDark ? scheme.outlineVariant : SaicPalette.iceBorder;
    final hasAvatar = avatarUrl?.trim().isNotEmpty ?? false;

    return SaicPressable(
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(SaicSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: SaicPalette.skySoft,
                  foregroundColor: SaicPalette.skyPrimary,
                  child: hasAvatar
                      ? ClipOval(
                          child: Image.network(
                            avatarUrl!.trim(),
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Text(
                              initials,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: SaicPalette.skyPrimary,
                              ),
                            ),
                          ),
                        )
                      : Text(
                          initials,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: SaicPalette.skyPrimary,
                          ),
                        ),
                ),
                const SizedBox(height: SaicSpacing.sm),
                Text(
                  fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (isVerified) ...[
                  const SizedBox(height: SaicSpacing.xs),
                  SaicStatusChip(
                    label: verifiedLabel,
                    tone: SaicTone.success,
                    icon: Icons.check_circle_rounded,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AcademicOverviewCard extends StatelessWidget {
  const _AcademicOverviewCard({
    required this.cgpa,
    required this.attendance,
    required this.isDark,
    required this.onTap,
  });

  final String cgpa;
  final String attendance;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = isDark ? const Color(0xFF102820) : const Color(0xFFEAF9F2);
    final border = isDark ? const Color(0xFF235342) : const Color(0xFFC5EEDB);

    return SaicPressable(
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(SaicSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Academic Overview',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? const Color(0xFF8BE5BC)
                              : const Color(0xFF0E6B4B),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: isDark
                          ? const Color(0xFF8BE5BC)
                          : const Color(0xFF0E6B4B),
                    ),
                  ],
                ),
                const SizedBox(height: SaicSpacing.md),
                _MetricLine(
                  label: 'CGPA',
                  value: cgpa,
                  valueColor: isDark
                      ? Colors.white
                      : SaicPalette.inkPrimary,
                  labelColor: scheme.onSurfaceVariant,
                ),
                const SizedBox(height: SaicSpacing.xs),
                _MetricLine(
                  label: 'Attendance',
                  value: attendance,
                  valueColor: SaicPalette.emerald,
                  labelColor: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricLine extends StatelessWidget {
  const _MetricLine({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.labelColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: labelColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: SaicSpacing.xs),
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: valueColor,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
