import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';

class TeacherDirectoryScreen extends StatefulWidget {
  const TeacherDirectoryScreen({super.key});

  @override
  State<TeacherDirectoryScreen> createState() => _TeacherDirectoryScreenState();
}

class _TeacherDirectoryScreenState extends State<TeacherDirectoryScreen> {
  late final AsyncDataCubit<List<TeacherDirectoryItemDto>> _cubit;
  String _search = '';

  @override
  void initState() {
    super.initState();
    final repo = context.read<AcademicModulesRepository>();
    _cubit = AsyncDataCubit(
      repo.fetchStudentTeachers,
      fallbackErrorMessage: 'Unable to load teachers directory.',
    );
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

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
                  onRefresh: _cubit.refresh,
                  child: BlocBuilder<
                    AsyncDataCubit<List<TeacherDirectoryItemDto>>,
                    AsyncDataState<List<TeacherDirectoryItemDto>>
                  >(
                    bloc: _cubit,
                    builder: (context, state) => switch (state) {
                      AsyncSuccess<List<TeacherDirectoryItemDto>>(
                        data: final teachers,
                      ) =>
                        () {
                          final q = _search.trim().toLowerCase();
                          final filtered = q.isEmpty
                              ? teachers
                              : teachers
                                    .where(
                                      (t) =>
                                          t.fullName.toLowerCase().contains(q) ||
                                          t.designation
                                              .toLowerCase()
                                              .contains(q) ||
                                          t.departmentCode
                                              .toLowerCase()
                                              .contains(q) ||
                                          t.departmentName
                                              .toLowerCase()
                                              .contains(q),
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
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SaicDetailHeading(
                                          icon: Icons.person_outline_rounded,
                                          title: teacher.fullName,
                                          subtitle:
                                              teacher.qualification != null &&
                                                  teacher
                                                      .qualification!
                                                      .isNotEmpty
                                              ? '${teacher.designation} • ${teacher.qualification}'
                                              : teacher.designation,
                                          trailing: SaicStatusChip(
                                            label: teacher.departmentCode,
                                            tone: SaicTone.info,
                                          ),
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
                                            children: [
                                              for (final subject
                                                  in teacher.assignedSubjects)
                                                SaicStatusChip(
                                                  label:
                                                      '${subject.subjectCode} (${subject.sectionName})',
                                                ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        }(),
                      AsyncFailure<List<TeacherDirectoryItemDto>>(
                        :final message,
                      ) =>
                        ListView(
                          padding: const EdgeInsets.all(SaicSpacing.md),
                          children: [
                            SaicErrorState(
                              message: message,
                              retryLabel: l10n.retryButton,
                              onRetry: _cubit.load,
                            ),
                          ],
                        ),
                      _ => const SaicSkeletonLoader(),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
