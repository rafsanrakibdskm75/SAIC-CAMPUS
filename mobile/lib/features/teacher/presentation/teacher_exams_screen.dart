import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../authentication/data/auth_repository.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../../core/widgets/saic_app_bar.dart';

final teacherExamsProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.read(academicModulesRepositoryProvider).fetchTeacherExams();
}, retry: (retryCount, error) => null);

class TeacherExamsScreen extends ConsumerWidget {
  const TeacherExamsScreen({super.key});

  Future<void> _openMarkEntry(
    BuildContext context,
    WidgetRef ref,
    String examId,
    String title,
    AppLocalizations l10n,
  ) async {
    try {
      final detail = await ref
          .read(academicModulesRepositoryProvider)
          .fetchExamDetail(examId);
      if (!context.mounted) return;
      final nested = detail['exam'] is Map<String, dynamic>;
      final exam = nested ? detail['exam'] as Map<String, dynamic> : detail;
      final components = (exam['components'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      final component = components.firstOrNull;
      List<Map<String, dynamic>> students;
      if (nested) {
        students = (detail['students'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(
              (s) => <String, dynamic>{
                'id': s['id'],
                'name': (s['user'] as Map<String, dynamic>?)?['fullName'],
                'number': s['studentIdNumber'] ?? s['student_id_number'],
              },
            )
            .toList();
      } else {
        final sectionId = exam['section_id'] as String?;
        if (sectionId == null) {
          throw StateError('The exam does not include a section.');
        }
        final roster = await ref
            .read(authRepositoryProvider)
            .fetchTeacherClassRoster(sectionId);
        students = roster
            .map(
              (s) => <String, dynamic>{
                'id': s['studentProfileId'] ?? s['student_profile_id'],
                'name': s['fullName'] ?? s['full_name'],
                'number': s['studentIdNumber'] ?? s['student_id_number'],
              },
            )
            .toList();
      }
      final existing = (exam['marks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (_) => _ExamMarksSheet(
          examId: examId,
          title: title,
          students: students,
          existing: existing,
          maxMarks: num.tryParse(
            '${component?['maxMarks'] ?? exam['max_marks'] ?? ''}',
          ),
          componentId: component?['id'] as String?,
          locked: exam['status'] == 'PUBLISHED' || exam['status'] == 'ARCHIVED',
        ),
      );
    } catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final examsAsync = ref.watch(teacherExamsProvider);

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.enterMarksButton)),
      body: SaicLayeredBody(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => ref.refresh(teacherExamsProvider.future),
            child: examsAsync.when(
              data: (exams) {
                if (exams.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicEmptyState(
                        icon: Icons.grading_outlined,
                        title: l10n.enterMarksButton,
                        description: l10n.noResultsPublishedBody,
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  itemCount: exams.length,
                  separatorBuilder: (ctx, i) =>
                      const SizedBox(height: SaicSpacing.xs),
                  itemBuilder: (context, index) {
                    final ex = exams[index];
                    final subject =
                        ex['subject'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final section =
                        ex['section'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final status = (ex['status'] as String?) ?? 'DRAFT';
                    return SaicSurfaceCard(
                      onTap: () => _openMarkEntry(
                        context,
                        ref,
                        ex['id'] as String,
                        (ex['title'] as String?) ?? '',
                        l10n,
                      ),
                      child: SaicDetailHeading(
                        icon: Icons.grading_outlined,
                        title: (ex['title'] as String?) ?? '',
                        subtitle: [
                          subject['code'] ?? ex['subject_code'] ?? '',
                          section['name'] ?? ex['section_code'] ?? '',
                          ex['examDate'] ?? ex['exam_date'] ?? '',
                        ].where((v) => v.toString().isNotEmpty).join(' • '),
                        trailing: SaicStatusChip(
                          label: status,
                          tone: status == 'PUBLISHED'
                              ? SaicTone.success
                              : SaicTone.info,
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const SaicLoadingView(),
              error: (err, _) => ListView(
                padding: const EdgeInsets.all(SaicSpacing.md),
                children: [
                  SaicErrorState(
                    message: err.toString(),
                    retryLabel: l10n.retryButton,
                    onRetry: () => ref.invalidate(teacherExamsProvider),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExamMarksSheet extends ConsumerStatefulWidget {
  const _ExamMarksSheet({
    required this.examId,
    required this.title,
    required this.students,
    required this.existing,
    required this.maxMarks,
    required this.componentId,
    required this.locked,
  });

  final String examId;
  final String title;
  final List<Map<String, dynamic>> students;
  final List<Map<String, dynamic>> existing;
  final num? maxMarks;
  final String? componentId;
  final bool locked;

  @override
  ConsumerState<_ExamMarksSheet> createState() => _ExamMarksSheetState();
}

class _ExamMarksSheetState extends ConsumerState<_ExamMarksSheet> {
  final controllers = <String, TextEditingController>{};
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    for (final student in widget.students) {
      final id = student['id'] as String?;
      if (id == null) continue;
      final mark = widget.existing
          .where((m) => m['student_profile_id'] == id)
          .firstOrNull;
      controllers[id] = TextEditingController(
        text: '${mark?['marks_obtained'] ?? ''}',
      );
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final marks = <Map<String, dynamic>>[];
    for (final entry in controllers.entries) {
      final text = entry.value.text.trim();
      if (text.isEmpty) continue;
      final value = num.tryParse(text);
      if (value == null ||
          !value.isFinite ||
          value < 0 ||
          widget.maxMarks == null ||
          value > widget.maxMarks!) {
        setState(
          () => error = 'Enter marks between 0 and ${widget.maxMarks ?? 0}.',
        );
        return;
      }
      marks.add({
        if (widget.componentId != null) 'examComponentId': widget.componentId,
        'studentProfileId': entry.key,
        'marksObtained': value,
      });
    }
    if (marks.isEmpty) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref
          .read(academicModulesRepositoryProvider)
          .submitExamMarks(examId: widget.examId, marks: marks);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.marksSavedMessage)));
    } catch (err) {
      if (mounted) {
        setState(() {
          saving = false;
          error = err.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: SaicSpacing.md,
          right: SaicSpacing.md,
          top: SaicSpacing.md,
          bottom: MediaQuery.viewInsetsOf(context).bottom + SaicSpacing.md,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SaicSectionHeader(title: widget.title),
              if (widget.maxMarks != null)
                Text('${l10n.studentMaxMarks}: ${widget.maxMarks}'),
              if (controllers.isEmpty) Text(l10n.noEnrolledStudentsBody),
              for (final student in widget.students)
                if (controllers.containsKey(student['id'])) ...[
                  const SizedBox(height: SaicSpacing.sm),
                  Text(
                    '${student['name'] ?? ''} · ${student['number'] ?? ''}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  TextField(
                    controller: controllers[student['id']],
                    enabled: !widget.locked && !saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.enterMarksButton,
                    ),
                  ),
                ],
              if (error != null) ...[
                const SizedBox(height: SaicSpacing.sm),
                SaicInlineFeedback(message: error!, tone: SaicTone.danger),
              ],
              if (!widget.locked && controllers.isNotEmpty) ...[
                const SizedBox(height: SaicSpacing.sm),
                FilledButton(
                  onPressed: saving || widget.maxMarks == null ? null : save,
                  child: Text(saving ? '…' : l10n.saveMarksButton),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
