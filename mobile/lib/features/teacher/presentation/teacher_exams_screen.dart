import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/widgets/saic_cards.dart';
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
    final detail = await ref
        .read(academicModulesRepositoryProvider)
        .fetchExamDetail(examId);
    if (!context.mounted) return;
    final exam =
        detail['exam'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final components =
        (exam['components'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .toList();
    final students = (detail['students'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .toList();
    final status = (exam['status'] as String?) ?? 'DRAFT';
    final isLocked = status == 'PUBLISHED' || status == 'ARCHIVED';
    final controllers = <String, TextEditingController>{};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.all(SaicSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(sheetCtx).textTheme.titleMedium),
            const SizedBox(height: SaicSpacing.xs),
            if (students.isEmpty || components.isEmpty)
              const Text('No enrolled students or components found.')
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: students.length,
                  itemBuilder: (_, idx) {
                    final st = students[idx];
                    final stId = st['id'] as String;
                    final user =
                        st['user'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final comp = components.first;
                    final compId = comp['id'] as String;
                    final key = '$compId:$stId';
                    final ctrl = controllers.putIfAbsent(
                      key,
                      TextEditingController.new,
                    );
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((user['fullName'] as String?) ?? ''),
                      subtitle: Text(
                        '${st['studentIdNumber']} • ${comp['name']} (/${comp['maxMarks']})',
                      ),
                      trailing: SizedBox(
                        width: 72,
                        child: TextField(
                          controller: ctrl,
                          enabled: !isLocked,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(hintText: '0'),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (!isLocked && students.isNotEmpty && components.isNotEmpty) ...[
              const SizedBox(height: SaicSpacing.sm),
              FilledButton(
                onPressed: () async {
                  final marks = <Map<String, dynamic>>[];
                  for (final entry in controllers.entries) {
                    final val = num.tryParse(entry.value.text.trim());
                    if (val != null) {
                      final parts = entry.key.split(':');
                      marks.add({
                        'examComponentId': parts[0],
                        'studentProfileId': parts[1],
                        'marksObtained': val,
                      });
                    }
                  }
                  if (marks.isNotEmpty) {
                    await ref
                        .read(academicModulesRepositoryProvider)
                        .submitExamMarks(examId: examId, marks: marks);
                    if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.marksSavedMessage)),
                      );
                    }
                  }
                },
                child: Text(l10n.saveMarksButton),
              ),
            ],
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      for (final c in controllers.values) {
        c.dispose();
      }
    });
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
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (ex['title'] as String?) ?? '',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '${subject['code'] ?? ''} • ${section['name'] ?? ''}',
                              ),
                            ],
                          ),
                        ),
                        SaicStatusChip(
                          label: status,
                          tone: status == 'PUBLISHED'
                              ? SaicTone.success
                              : SaicTone.info,
                        ),
                      ],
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
      )
      ),
    );
  }
}
