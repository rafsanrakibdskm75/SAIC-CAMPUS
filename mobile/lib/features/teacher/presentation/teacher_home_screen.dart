import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/permissions/app_role.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_entrance.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../blueprint/presentation/teacher_blueprint_screens.dart';
import '../../authentication/data/auth_repository.dart';
import '../../notifications/application/notifications_controller.dart';
import '../../routine/presentation/routine_screen.dart';

final teacherAssignmentsProvider =
    FutureProvider<TeacherAssignmentsResponseDto>((ref) async {
      // Watch user id so account switches reload assignments cleanly.
      ref.watch(authControllerProvider.select((state) => state.user?.id));
      return ref.read(authRepositoryProvider).fetchTeacherAssignments();
    }, retry: (retryCount, error) => null);

final teacherNoticesProvider = FutureProvider<List<NoticeDto>>((ref) async {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.read(academicModulesRepositoryProvider).fetchTeacherNotices();
}, retry: (retryCount, error) => null);

class TeacherHomeScreen extends ConsumerWidget {
  const TeacherHomeScreen({super.key});

  String _greeting(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l10n.greetingMorning;
    if (hour < 17) return l10n.greetingAfternoon;
    return l10n.greetingEvening;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final assignmentsAsync = ref.watch(teacherAssignmentsProvider);
    final routineAsync = ref.watch(teacherRoutineProvider);
    final unreadCount = ref.watch(unreadNotificationCountProvider).value ?? 0;
    final scheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth > 1152
        ? (screenWidth - 1120) / 2 + SaicSpacing.md
        : screenWidth >= 760
        ? SaicSpacing.xl
        : SaicSpacing.md;
    final canGradeExams =
        authState.user?.permissions.contains(AppPermissions.assignmentGrade) ??
        false;

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SaicPortalSliverAppBar(
            title: l10n.teacherHomeTitle,
            tagline: l10n.teacherPortalTagline,
            fullName: authState.user?.fullName,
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
              onRefresh: () async {
                ref.invalidate(teacherAssignmentsProvider);
                ref.invalidate(teacherRoutineProvider);
                ref.invalidate(teacherNoticesProvider);
                await ref.read(teacherAssignmentsProvider.future);
              },
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: SaicSpacing.md,
                ),
                children: [
                  SaicEntrance(
                    index: 0,
                    child: assignmentsAsync.when(
                      data: (data) => SaicHeroIdentityCard(
                        greeting: '${_greeting(l10n)},',
                        fullName: authState.user?.fullName ?? '',
                        badgeLabel: l10n.verifiedFacultyBadge,
                        leftIcon: Icons.workspace_premium_outlined,
                        leftValue: data.designation.isNotEmpty
                            ? data.designation
                            : l10n.teacherHomeTitle,
                        rightIcon: Icons.account_balance_outlined,
                        rightTitle: data.departmentName,
                        onAvatarTap: () => context.go('/teacher/profile'),
                      ),
                      loading: () => SaicHeroIdentityCard(
                        greeting: '${_greeting(l10n)},',
                        fullName: authState.user?.fullName ?? '',
                        badgeLabel: l10n.verifiedFacultyBadge,
                        footerWidget: const LinearProgressIndicator(),
                      ),
                      error: (err, st) => SaicHeroIdentityCard(
                        greeting: '${_greeting(l10n)},',
                        fullName: authState.user?.fullName ?? '',
                        badgeLabel: l10n.verifiedFacultyBadge,
                      ),
                    ),
                  ),
                  const SizedBox(height: SaicSpacing.lg),

                  assignmentsAsync.when(
                    data: (data) {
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
                            onAction: () => context.go('/teacher/routine'),
                          ),
                          const SizedBox(height: SaicSpacing.sm),
                          routineAsync.when(
                            data: (routineResult) {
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
                                  routineResult.data
                                      .where(
                                        (e) => e.weekday.toUpperCase() == today,
                                      )
                                      .toList()
                                    ..sort(
                                      (a, b) =>
                                          a.startTime.compareTo(b.startTime),
                                    );
                              if (entries.isEmpty) {
                                return SaicSurfaceCard(
                                  onTap: () => context.go('/teacher/routine'),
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
                            },
                            loading: () => const LinearProgressIndicator(),
                            error: (err, _) => SaicErrorState(
                              message: err.toString(),
                              retryLabel: l10n.retryButton,
                              onRetry: () =>
                                  ref.invalidate(teacherRoutineProvider),
                            ),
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
                          const SizedBox(height: SaicSpacing.xs),
                          if (canGradeExams) ...[
                            SaicQuickActionTile(
                              icon: Icons.grading_outlined,
                              label: l10n.enterMarksButton,
                              onTap: () => context.push('/teacher/exams'),
                            ),
                            const SizedBox(height: SaicSpacing.xs),
                          ],
                          if (authState.user?.permissions.contains(
                                'resource.manage',
                              ) ??
                              false) ...[
                            SaicQuickActionTile(
                              icon: Icons.menu_book_outlined,
                              label: l10n.teacherMaterialsTitle,
                              onTap: () => context.push('/teacher/materials'),
                            ),
                            const SizedBox(height: SaicSpacing.xs),
                          ],
                          if ((authState.user?.permissions.contains(
                                    'assignment.create',
                                  ) ??
                                  false) ||
                              (authState.user?.permissions.contains(
                                    'assignment.grade',
                                  ) ??
                                  false)) ...[
                            SaicQuickActionTile(
                              icon: Icons.assignment_outlined,
                              label: l10n.teacherAssignmentsTitle,
                              onTap: () => context.push('/teacher/assignments'),
                            ),
                            const SizedBox(height: SaicSpacing.xs),
                          ],
                          SaicQuickActionTile(
                            icon: Icons.chat_bubble_outline,
                            label: l10n.campusMessagesTitle,
                            onTap: () => context.push('/teacher/messages'),
                          ),
                          const SizedBox(height: SaicSpacing.xs),
                          SaicQuickActionTile(
                            icon: Icons.person_add_alt_1_outlined,
                            label: l10n.guideStudentsTitle,
                            onTap: () =>
                                context.push('/teacher/guide-students'),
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
                    },
                    loading: () => const SaicLoadingView(),
                    error: (err, _) => SaicErrorState(
                      message: err.toString(),
                      retryLabel: l10n.retryButton,
                      onRetry: () => ref.invalidate(teacherAssignmentsProvider),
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
