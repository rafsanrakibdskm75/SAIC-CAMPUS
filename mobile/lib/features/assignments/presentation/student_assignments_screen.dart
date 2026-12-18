import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/download_launcher.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../academic_modules/presentation/document_file_picker.dart';
import '../../authentication/application/auth_controller.dart';
import '../../../core/widgets/saic_app_bar.dart';

final studentAssignmentsProvider = FutureProvider<List<StudentAssignmentDto>>((
  ref,
) async {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.read(academicModulesRepositoryProvider).fetchStudentAssignments();
}, retry: (retryCount, error) => null);

class StudentAssignmentsScreen extends ConsumerWidget {
  const StudentAssignmentsScreen({super.key});

  Future<void> _openSubmitDialog(
    BuildContext context,
    WidgetRef ref,
    StudentAssignmentDto assignment,
    AppLocalizations l10n,
  ) async {
    final textController = TextEditingController(
      text: assignment.mySubmission?.textContent ?? '',
    );
    PickedAcademicDocument? pickedFile;
    String? errorText;
    bool uploading = false;
    double? progress;

    await showDialog<void>(
      context: context,
      barrierDismissible: !uploading,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => PopScope(
          canPop: !uploading,
          child: AlertDialog(
            title: Text(assignment.title),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: textController,
                    enabled: !uploading,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: l10n.studentSubmissionNotes,
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: SaicSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  setDlgState(() => errorText = null);
                                  try {
                                    final doc = await ref.read(
                                      academicDocumentPickerProvider,
                                    )();
                                    if (doc != null && ctx.mounted) {
                                      setDlgState(() => pickedFile = doc);
                                    }
                                  } catch (err) {
                                    if (ctx.mounted) {
                                      setDlgState(
                                        () => errorText = err.toString(),
                                      );
                                    }
                                  }
                                },
                          icon: const Icon(Icons.attach_file, size: 16),
                          label: Text(
                            pickedFile == null
                                ? l10n.attachFileButton
                                : pickedFile!.filename,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (pickedFile != null && !uploading)
                        IconButton(
                          tooltip: l10n.cancelButton,
                          onPressed: () => setDlgState(() => pickedFile = null),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                  if (uploading) ...[
                    const SizedBox(height: SaicSpacing.xs),
                    LinearProgressIndicator(value: progress),
                  ],
                  if (errorText != null) ...[
                    const SizedBox(height: SaicSpacing.xs),
                    SaicInlineFeedback(
                      message: errorText!,
                      tone: SaicTone.danger,
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: uploading
                    ? null
                    : () => Navigator.of(dialogCtx).pop(),
                child: Text(l10n.cancelButton),
              ),
              FilledButton(
                onPressed: uploading
                    ? null
                    : () async {
                        final trimmedText = textController.text.trim();
                        if (trimmedText.isEmpty && pickedFile == null) {
                          setDlgState(
                            () => errorText = 'Enter submission text or attach a supported file.',
                          );
                          return;
                        }
                        setDlgState(() {
                          uploading = true;
                          errorText = null;
                          progress = pickedFile != null ? 0 : null;
                        });
                        try {
                          await ref
                              .read(academicModulesRepositoryProvider)
                              .submitStudentAssignment(
                                assignmentId: assignment.id,
                                textContent: trimmedText.isEmpty
                                    ? null
                                    : trimmedText,
                                fileBytes: pickedFile?.bytes,
                                filename: pickedFile?.filename,
                                onSendProgress: (sent, total) {
                                  if (total > 0 && ctx.mounted) {
                                    setDlgState(() => progress = sent / total);
                                  }
                                },
                              );
                          ref.invalidate(studentAssignmentsProvider);
                          if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(l10n.assignmentSubmittedMessage),
                              ),
                            );
                          }
                        } catch (err) {
                          if (ctx.mounted) {
                            setDlgState(() {
                              uploading = false;
                              progress = null;
                              errorText = err.toString();
                            });
                          }
                        }
                      },
                child: Text(l10n.submitAssignmentButton),
              ),
            ],
          ),
        ),
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 350),
      textController.dispose,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final assignmentsAsync = ref.watch(studentAssignmentsProvider);

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.assignmentsTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => ref.refresh(studentAssignmentsProvider.future),
            child: assignmentsAsync.when(
              data: (items) {
                return SaicLazyListView<StudentAssignmentDto>(
                  items: items,
                  itemSpacing: SaicSpacing.xs,
                  emptyWidget: SaicEmptyState(
                    icon: Icons.assignment_outlined,
                    title: l10n.assignmentsTitle,
                    description: l10n.noAssignmentsBody,
                  ),
                  itemBuilder: (context, item, index) {
                    final sub = item.mySubmission;
                    return SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SaicDetailHeading(
                            icon: Icons.assignment_outlined,
                            title: '${item.subjectCode} — ${item.title}',
                            trailing: SaicStatusChip(
                              label: (sub?.status ?? 'PENDING').replaceAll(
                                '_',
                                ' ',
                              ),
                              tone: sub?.status == 'GRADED'
                                  ? SaicTone.success
                                  : sub?.status == 'RETURNED_FOR_REVISION' ||
                                        sub?.status == 'LATE_SUBMITTED'
                                  ? SaicTone.warning
                                  : sub != null
                                  ? SaicTone.info
                                  : SaicTone.warning,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.instructions,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: SaicSpacing.xs),
                          Text(
                            '${l10n.studentMaxMarks}: ${item.maxMarks}\n${l10n.studentDueLabel}: ${DateTime.tryParse(item.dueAtUtc) == null ? item.dueAtUtc : MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(item.dueAtUtc).toLocal())}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          if (sub?.attachmentFilename != null &&
                              sub!.attachmentFilename!.isNotEmpty) ...[
                            const SizedBox(height: SaicSpacing.xs),
                            TextButton.icon(
                              onPressed: () async {
                                try {
                                  final dl = await ref
                                      .read(academicModulesRepositoryProvider)
                                      .fetchSubmissionDownload(sub.id);
                                  await ref
                                      .read(downloadLauncherProvider)
                                      .launchDownload(
                                        (dl['downloadUrl'] as String?) ?? '',
                                      );
                                } catch (err) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err.toString())),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.download, size: 16),
                              label: Text(sub.attachmentFilename!),
                            ),
                          ],
                          if (sub?.marksAwarded != null) ...[
                            const SizedBox(height: SaicSpacing.xs),
                            Text(
                              '${sub!.marksAwarded} / ${item.maxMarks}${sub.feedback != null ? ' • ${sub.feedback}' : ''}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                          if (sub?.feedback != null &&
                              sub!.feedback!.isNotEmpty &&
                              sub.marksAwarded == null) ...[
                            const SizedBox(height: SaicSpacing.xs),
                            Text(
                              sub.feedback!,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ],
                          if (sub == null ||
                              sub.status == 'RETURNED_FOR_REVISION' ||
                              (item.allowResubmission &&
                                  sub.status != 'GRADED')) ...[
                            const SizedBox(height: SaicSpacing.sm),
                            FilledButton(
                              onPressed: () =>
                                  _openSubmitDialog(context, ref, item, l10n),
                              child: Text(l10n.submitAssignmentButton),
                            ),
                          ],
                        ],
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
                    onRetry: () => ref.invalidate(studentAssignmentsProvider),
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
