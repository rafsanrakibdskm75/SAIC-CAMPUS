import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../../core/widgets/saic_app_bar.dart';

final studentTeacherDirectoryProvider =
    FutureProvider<List<TeacherDirectoryItemDto>>((ref) async {
      ref.watch(authControllerProvider.select((s) => s.user?.id));
      return ref.read(academicModulesRepositoryProvider).fetchStudentTeachers();
    }, retry: (retryCount, error) => null);

class TeacherDirectoryScreen extends ConsumerStatefulWidget {
  const TeacherDirectoryScreen({super.key});

  @override
  ConsumerState<TeacherDirectoryScreen> createState() =>
      _TeacherDirectoryScreenState();
}

class _TeacherDirectoryScreenState
    extends ConsumerState<TeacherDirectoryScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final teachersAsync = ref.watch(studentTeacherDirectoryProvider);

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.teacherDirectoryTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SaicSpacing.md,
                SaicSpacing.md,
                SaicSpacing.md,
                SaicSpacing.xs,
              ),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.searchTeachersHint,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() => _search = value),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    ref.refresh(studentTeacherDirectoryProvider.future),
                child: teachersAsync.when(
                  data: (teachers) {
                    final q = _search.trim().toLowerCase();
                    final filtered = q.isEmpty
                        ? teachers
                        : teachers
                              .where(
                                (t) =>
                                    t.fullName.toLowerCase().contains(q) ||
                                    t.designation.toLowerCase().contains(q) ||
                                    t.departmentCode.toLowerCase().contains(
                                      q,
                                    ) ||
                                    t.departmentName.toLowerCase().contains(q),
                              )
                              .toList();

                    return SaicLazyListView<TeacherDirectoryItemDto>(
                      items: filtered,
                      itemSpacing: SaicSpacing.xs,
                      emptyWidget: SaicEmptyState(
                        icon: Icons.people_outline,
                        title: l10n.teacherDirectoryTitle,
                        description: l10n.teacherDirectoryEmptyBody,
                      ),
                      itemBuilder: (context, teacher, index) {
                        return SaicStaggeredEntrance(
                          index: index,
                          child: Semantics(
                            container: true,
                            label:
                                '${teacher.fullName}, ${teacher.designation}, ${teacher.departmentCode}',
                            child: SaicSurfaceCard(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SaicIconBadge(
                                    icon: Icons.person_outline_rounded,
                                  ),
                                  const SizedBox(width: SaicSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                teacher.fullName,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(
                                              width: SaicSpacing.xs,
                                            ),
                                            SaicStatusChip(
                                              label: teacher.departmentCode,
                                              tone: SaicTone.info,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          teacher.qualification != null &&
                                                  teacher
                                                      .qualification!
                                                      .isNotEmpty
                                              ? '${teacher.designation} • ${teacher.qualification}'
                                              : teacher.designation,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                        if (teacher
                                            .assignedSubjects
                                            .isNotEmpty) ...[
                                          const SizedBox(
                                            height: SaicSpacing.xs,
                                          ),
                                          Wrap(
                                            spacing: SaicSpacing.xxs,
                                            runSpacing: SaicSpacing.xxs,
                                            children: teacher.assignedSubjects
                                                .map(
                                                  (s) => SaicStatusChip(
                                                    label:
                                                        '${s.subjectCode} (${s.sectionName})',
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                  loading: () => const SaicSkeletonLoader(),
                  error: (err, _) => ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicErrorState(
                        message: err.toString(),
                        retryLabel: l10n.retryButton,
                        onRetry: () =>
                            ref.invalidate(studentTeacherDirectoryProvider),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      )
      ),
    );
  }
}
