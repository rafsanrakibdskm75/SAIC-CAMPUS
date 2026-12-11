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
      appBar: SaicPortalAppBar(
        title: l10n.teacherHomeTitle,
        fullName: authState.user?.fullName,
        unreadNotificationsCount: unreadCount,
        onNotificationsPressed: () => context.push('/teacher/notifications'),
        onProfilePressed: () => context.go('/teacher/profile'),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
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
                child: SaicSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _greeting(l10n),
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        authState.user?.fullName ?? '',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: SaicSpacing.sm),
                      assignmentsAsync.when(
                        data: (data) => Wrap(
                          spacing: SaicSpacing.xs,
                          runSpacing: SaicSpacing.xs,
                          children: [
                            if (data.designation.isNotEmpty)
                              SaicStatusChip(
                                label: data.designation,
                                tone: SaicTone.info,
                              ),
                            if (data.departmentName.isNotEmpty)
                              SaicStatusChip(label: data.departmentName),
                          ],
                        ),
                        loading: () => const LinearProgressIndicator(),
                        error: (err, st) => const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: SaicSpacing.md),

              assignmentsAsync.when(
                data: (data) {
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
                      if (canGradeExams) ...[
                        const SizedBox(height: SaicSpacing.xs),
                        SaicSurfaceCard(
                          onTap: () => context.push('/teacher/exams'),
                          child: Row(
                            children: [
                              Icon(
                                Icons.grading_outlined,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: SaicSpacing.sm),
                              Expanded(
                                child: Text(
                                  l10n.enterMarksButton,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                        ),
                      ],
                      if (authState.user?.permissions.contains(
                            'resource.manage',
                          ) ??
                          false) ...[
                        const SizedBox(height: SaicSpacing.xs),
                        SaicSurfaceCard(
                          onTap: () => context.push('/teacher/materials'),
                          child: Row(
                            children: [
                              Icon(
                                Icons.menu_book_outlined,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: SaicSpacing.sm),
                              Expanded(
                                child: Text(
                                  l10n.teacherMaterialsTitle,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                        ),
                      ],
                      if ((authState.user?.permissions.contains(
                                'assignment.create',
                              ) ??
                              false) ||
                          (authState.user?.permissions.contains(
                                'assignment.grade',
                              ) ??
                              false)) ...[
                        const SizedBox(height: SaicSpacing.xs),
                        SaicSurfaceCard(
                          onTap: () => context.push('/teacher/assignments'),
                          child: Row(
                            children: [
                              Icon(
                                Icons.assignment_outlined,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: SaicSpacing.sm),
                              Expanded(
                                child: Text(
                                  l10n.teacherAssignmentsTitle,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: SaicSpacing.xs),
                      SaicSurfaceCard(
                        onTap: () => context.push('/teacher/messages'),
                        child: Row(
                          children: [
                            Icon(
                              Icons.chat_bubble_outline,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Text(
                                'Campus Messages',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      SaicSurfaceCard(
                        onTap: () => context.push('/teacher/guide-students'),
                        child: Row(
                          children: [
                            Icon(
                              Icons.person_add_alt_1_outlined,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Text(
                                'Guide Teacher: Students',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.lg),
                      SaicSectionHeader(
                        title: l10n.todayTeachingScheduleTitle,
                        actionLabel: l10n.routineTabLabel,
                        onAction: () => context.go('/teacher/routine'),
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      routineAsync.when(
                        data: (routineResult) {
                          final entries = routineResult.data;
                          return entries.isEmpty
                              ? SaicSurfaceCard(
                                  onTap: () => context.go('/teacher/routine'),
                                  child: Text(l10n.routineEmptyTitle),
                                )
                              : Column(
                                  children: entries
                                      .take(3)
                                      .map(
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
                                      )
                                      .toList(),
                                );
                        },
                        loading: () => const LinearProgressIndicator(),
                        error: (err, _) => SaicErrorState(
                          message: err.toString(),
                          retryLabel: l10n.retryButton,
                          onRetry: () => ref.invalidate(teacherRoutineProvider),
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      SaicSurfaceCard(
                        onTap: () => context.push('/teacher/messages'),
                        child: Row(
                          children: [
                            Icon(
                              Icons.chat_bubble_outline,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Text(
                                'Campus Messages',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.xs),
                      SaicSurfaceCard(
                        onTap: () => context.push('/teacher/guide-students'),
                        child: Row(
                          children: [
                            Icon(
                              Icons.person_add_alt_1_outlined,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(
                              child: Text(
                                'Guide Teacher: Students',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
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
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  '${item.subjectCode} — ${item.subjectName}',
                                ),
                                subtitle: Text(
                                  [
                                    if (item.batchName.isNotEmpty)
                                      item.batchName,
                                    item.sectionName,
                                    item.termName,
                                  ].where((s) => s.isNotEmpty).join(' • '),
                                ),
                                trailing: const Icon(Icons.chevron_right),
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
            ],
          ),
        ),
      )
      ),
    );
  }
}
