import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../../core/widgets/saic_app_bar.dart';

final studentAutoBoardResultProvider = FutureProvider<Map<String, dynamic>?>((
  ref,
) async {
  final roll =
      ref.watch(authControllerProvider.select((s) => s.user?.studentIdNumber)) ??
      '';
  if (!RegExp(r'^\d{6,10}$').hasMatch(roll.trim())) {
    return null;
  }
  final res = await ref
      .read(dioProvider)
      .get<Map<String, dynamic>>(
        '/board-results/lookup',
        queryParameters: {
          'roll': roll.trim(),
          'curriculum': 'diploma_in_engineering',
          'regulation': '2022',
        },
      );
  return res.data?['data'] as Map<String, dynamic>?;
}, retry: (retryCount, error) => null);

final studentResultsProvider = FutureProvider<List<StudentExamResultDto>>((
  ref,
) async {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.read(academicModulesRepositoryProvider).fetchStudentResults();
}, retry: (retryCount, error) => null);

class StudentResultsScreen extends ConsumerWidget {
  const StudentResultsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final resultsAsync = ref.watch(studentResultsProvider);
    final boardAsync = ref.watch(studentAutoBoardResultProvider);
    final savedRoll = ref.watch(
      authControllerProvider.select((s) => s.user?.studentIdNumber),
    );
    final hasBoardRoll =
        savedRoll != null && RegExp(r'^\d{6,10}$').hasMatch(savedRoll.trim());

    Widget buildBoardCard() {
      if (!hasBoardRoll) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: SaicSpacing.md),
        child: SaicSurfaceCard(
          child: boardAsync.when(
            loading: () => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BTEB Board Result (Roll: $savedRoll)',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
            ),
            error: (err, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BTEB Board Result (Roll: $savedRoll)',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(err.toString(), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            data: (data) {
              if (data == null) return const SizedBox.shrink();
              final sems =
                  (data['semesterResults'] as List<dynamic>?) ??
                  const <dynamic>[];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Official BTEB Result (Roll: ${data['roll'] ?? savedRoll})',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (data['institute'] is Map &&
                      data['institute']['name'] != null)
                    Text(
                      '${data['institute']['name']}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const Divider(height: SaicSpacing.sm),
                  if (sems.isEmpty)
                    const Text('Result loaded; no semester GPA entries yet.')
                  else
                    ...sems.map((raw) {
                      final s = raw as Map<String, dynamic>;
                      final examList = s['exam_results'] as List<dynamic>?;
                      final entry =
                          (examList != null && examList.isNotEmpty
                              ? examList.first as Map<String, dynamic>
                              : s);
                      final gpa = entry['gpa'] ?? entry['cgpa'] ?? '—';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Semester ${s['semester'] ?? s['term'] ?? '-'}'),
                            Text(
                              'GPA: $gpa',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              );
            },
          ),
        ),
      );
    }

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.examResultsTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(studentAutoBoardResultProvider);
            final _ = await ref.refresh(studentResultsProvider.future);
          },
          child: resultsAsync.when(
            data: (results) {
              if (results.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: [
                    buildBoardCard(),
                    SaicEmptyState(
                      icon: Icons.grading_outlined,
                      title: l10n.examResultsTitle,
                      description: l10n.noResultsPublishedBody,
                    ),
                  ],
                );
              }
              return ListView(
                padding: const EdgeInsets.all(SaicSpacing.md),
                children: [
                  buildBoardCard(),
                  ...results.map((res) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
                      child: SaicSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${res.subjectCode} — ${res.title}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                                if (res.gradingConfigured &&
                                    res.letterGrade != null)
                                  SaicStatusChip(
                                    label:
                                        '${res.letterGrade} (${res.gradePoint ?? ''})',
                                    tone: SaicTone.success,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ...res.components.map(
                              (c) => Text(
                                '${c.name}: ${c.marksObtained ?? '—'} / ${c.maxMarks}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            const Divider(height: SaicSpacing.sm),
                            Text(
                              'Total: ${res.totalObtained ?? '—'} / ${res.totalMaxMarks}${res.percentage != null ? ' (${res.percentage}%)' : ''}',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            if (!res.gradingConfigured)
                              Text(
                                l10n.gradingNotConfiguredLabel,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              );
            },
            loading: () => const SaicLoadingView(),
            error: (err, _) => ListView(
              padding: const EdgeInsets.all(SaicSpacing.md),
              children: [
                SaicErrorState(
                  message: err.toString(),
                  retryLabel: l10n.retryButton,
                  onRetry: () => ref.invalidate(studentResultsProvider),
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
