import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/download_launcher.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../academic_modules/presentation/document_file_picker.dart';

class StudentAssignmentsScreen extends StatefulWidget {
  const StudentAssignmentsScreen({super.key});

  @override
  State<StudentAssignmentsScreen> createState() =>
      _StudentAssignmentsScreenState();
}

class _StudentAssignmentsScreenState extends State<StudentAssignmentsScreen> {
  late final AsyncDataCubit<List<StudentAssignmentDto>> _cubit;

  @override
  void initState() {
    super.initState();
    final repo = context.read<AcademicModulesRepository>();
    _cubit = AsyncDataCubit(
      repo.fetchStudentAssignments,
      fallbackErrorMessage: 'Unable to load assignments.',
    );
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<void> _openSubmitDialog(
    BuildContext context,
    StudentAssignmentDto assignment,
    AppLocalizations l10n,
  ) async {
    final repo = context.read<AcademicModulesRepository>();
    final docPicker = context.read<AcademicDocumentPickerFn>();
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
                                    final doc = await docPicker();
                                    if (doc != null && ctx.mounted) {
                                      setDlgState(() => pickedFile = doc);
                                    }
                                  } catch (err) {
                                    if (ctx.mounted) {
                                      setDlgState(
                                        () => errorText = SaicApiError.message(
                                          err,
                                          fallback: 'Could not attach file.',
                                        ),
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
                          await repo.submitStudentAssignment(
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
                          _cubit.load();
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
                              errorText = SaicApiError.message(
                                err,
                                fallback: 'Could not submit assignment.',
                              );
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.assignmentsTitle)),
      body: SaicLayeredBody(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _cubit.refresh,
            child: BlocBuilder<
              AsyncDataCubit<List<StudentAssignmentDto>>,
              AsyncDataState<List<StudentAssignmentDto>>
            >(
              bloc: _cubit,
              builder: (context, state) => switch (state) {
                AsyncSuccess<List<StudentAssignmentDto>>(data: final items) =>
                  SaicLazyListView<StudentAssignmentDto>(
                  items: items,
                  itemSpacing: SaicSpacing.xs,
                  emptyWidget: SaicEmptyState(
                    icon: Icons.assignment_outlined,
                    title: l10n.assignmentsTitle,
                    description: l10n.noAssignmentsBody,
                  ),
                  itemBuilder: (context, item, index) {
                    final sub = item.mySubmission;
                    return SaicStaggeredEntrance(
                      index: index,
                      child: SaicSurfaceCard(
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
                                final repo = context
                                    .read<AcademicModulesRepository>();
                                final launcher = context
                                    .read<DownloadLauncher>();
                                try {
                                  final dl = await repo.fetchSubmissionDownload(
                                    sub.id,
                                  );
                                  await launcher.launchDownload(
                                    (dl['downloadUrl'] as String?) ?? '',
                                  );
                                } catch (err) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          SaicApiError.message(
                                            err,
                                            fallback: 'Unable to open file.',
                                          ),
                                        ),
                                      ),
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
                                  _openSubmitDialog(context, item, l10n),
                              child: Text(l10n.submitAssignmentButton),
                            ),
                          ],
                        ],
                      ),
                    ),
                    );
                  },
                ),
                AsyncFailure<List<StudentAssignmentDto>>(:final message) =>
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
      ),
    );
  }
}
