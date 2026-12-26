import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/download_launcher.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../academic_modules/presentation/document_file_picker.dart';
import '../../authentication/data/auth_repository.dart';

class TeacherAssignmentsScreen extends StatefulWidget {
  const TeacherAssignmentsScreen({super.key});

  @override
  State<TeacherAssignmentsScreen> createState() =>
      _TeacherAssignmentsScreenState();
}

class _TeacherAssignmentsScreenState extends State<TeacherAssignmentsScreen> {
  late final AsyncDataCubit<TeacherAssignmentsResponseDto> _offeringsCubit;
  late final AsyncDataCubit<List<Map<String, dynamic>>> _assignmentsCubit;

  @override
  void initState() {
    super.initState();
    _offeringsCubit = AsyncDataCubit(
      context.read<AuthRepository>().fetchTeacherAssignments,
      fallbackErrorMessage: 'Unable to load assigned classes.',
    );
    _assignmentsCubit = AsyncDataCubit(
      context.read<AcademicModulesRepository>().fetchTeacherAssignments,
      fallbackErrorMessage: 'Unable to load assignments.',
    );
  }

  @override
  void dispose() {
    _offeringsCubit.close();
    _assignmentsCubit.close();
    super.dispose();
  }

  Future<void> _openCreateSheet(
    BuildContext context,
    List<TeacherAssignmentItemDto> offerings,
    AppLocalizations l10n,
  ) async {
    final modulesRepo = context.read<AcademicModulesRepository>();
    final docPicker = context.read<AcademicDocumentPickerFn>();
    if (offerings.isEmpty) return;
    final titleCtrl = TextEditingController();
    final instructionsCtrl = TextEditingController();
    final maxMarksCtrl = TextEditingController(text: '20');
    String offeringId = offerings.first.id;
    String status = 'PUBLISHED';
    DateTime dueDate = DateTime.now().add(const Duration(days: 7));
    PickedAcademicDocument? pickedFile;
    String? errorText;
    bool submitting = false;
    double? progress;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              left: SaicSpacing.md,
              right: SaicSpacing.md,
              top: SaicSpacing.md,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + SaicSpacing.md,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.createAssignmentButton,
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  const SizedBox(height: SaicSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: offeringId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Subject Offering',
                    ),
                    items: offerings
                        .map(
                          (o) => DropdownMenuItem<String>(
                            value: o.id,
                            child: Text('${o.subjectCode} • ${o.sectionName}'),
                          ),
                        )
                        .toList(),
                    onChanged: submitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setSheetState(() => offeringId = val);
                            }
                          },
                  ),
                  const SizedBox(height: SaicSpacing.xs),
                  TextField(
                    controller: titleCtrl,
                    enabled: !submitting,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: SaicSpacing.xs),
                  TextField(
                    controller: instructionsCtrl,
                    enabled: !submitting,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Instructions',
                    ),
                  ),
                  const SizedBox(height: SaicSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: maxMarksCtrl,
                          enabled: !submitting,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Max Marks',
                          ),
                        ),
                      ),
                      const SizedBox(width: SaicSpacing.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: submitting
                              ? null
                              : () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: dueDate,
                                    firstDate: DateTime.now(),
                                    lastDate: DateTime.now().add(
                                      const Duration(days: 365),
                                    ),
                                  );
                                  if (picked != null) {
                                    setSheetState(() => dueDate = picked);
                                  }
                                },
                          icon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                          ),
                          label: Text(DateFormat('yyyy-MM-dd').format(dueDate)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SaicSpacing.xs),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(
                      labelText: 'Initial Status',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'PUBLISHED',
                        child: Text('PUBLISHED'),
                      ),
                      DropdownMenuItem(value: 'DRAFT', child: Text('DRAFT')),
                    ],
                    onChanged: submitting
                        ? null
                        : (val) {
                            if (val != null) setSheetState(() => status = val);
                          },
                  ),
                  const SizedBox(height: SaicSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: submitting
                              ? null
                              : () async {
                                  setSheetState(() => errorText = null);
                                  try {
                                    final doc = await docPicker();
                                    if (doc != null && ctx.mounted) {
                                      setSheetState(() => pickedFile = doc);
                                    }
                                  } catch (err) {
                                    if (ctx.mounted) {
                                      setSheetState(
                                        () => errorText = SaicApiError.message(
                                          err,
                                          fallback: 'Could not attach file.',
                                        ),
                                      );
                                    }
                                  }
                                },
                          icon: const Icon(Icons.attach_file),
                          label: Text(
                            pickedFile == null
                                ? l10n.attachFileButton
                                : pickedFile!.filename,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (pickedFile != null && !submitting)
                        IconButton(
                          tooltip: l10n.cancelButton,
                          onPressed: () =>
                              setSheetState(() => pickedFile = null),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                  if (submitting) ...[
                    const SizedBox(height: SaicSpacing.xs),
                    LinearProgressIndicator(value: progress),
                  ],
                  if (errorText != null) ...[
                    const SizedBox(height: SaicSpacing.xs),
                    Text(
                      errorText!,
                      style: Theme.of(ctx).textTheme.bodySmall
                          ?.copyWith(color: Theme.of(ctx).colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: SaicSpacing.sm),
                  FilledButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            final maxMarks = num.tryParse(
                              maxMarksCtrl.text.trim(),
                            );
                            if (titleCtrl.text.trim().isEmpty ||
                                instructionsCtrl.text.trim().isEmpty ||
                                maxMarks == null ||
                                maxMarks <= 0) {
                              setSheetState(
                                () => errorText = 'Title, instructions, and positive max marks are required.',
                              );
                              return;
                            }
                            setSheetState(() {
                              submitting = true;
                              errorText = null;
                              progress = 0;
                            });
                            try {
                              await modulesRepo.createTeacherAssignment(
                                    subjectOfferingId: offeringId,
                                    title: titleCtrl.text.trim(),
                                    instructions: instructionsCtrl.text.trim(),
                                    dueAtUtc: DateTime.utc(
                                      dueDate.year,
                                      dueDate.month,
                                      dueDate.day,
                                      23,
                                      59,
                                    ).toIso8601String(),
                                    maxMarks: maxMarks,
                                    status: status,
                                    fileBytes: pickedFile?.bytes,
                                    filename: pickedFile?.filename,
                                    onSendProgress: (sent, total) {
                                      if (total > 0 && ctx.mounted) {
                                        setSheetState(
                                          () => progress = sent / total,
                                        );
                                      }
                                    },
                                  );
                              _assignmentsCubit.load();
                              if (sheetCtx.mounted) {
                                Navigator.of(sheetCtx).pop();
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      l10n.assignmentCreatedMessage,
                                    ),
                                  ),
                                );
                              }
                            } catch (err) {
                              if (ctx.mounted) {
                                setSheetState(() {
                                  submitting = false;
                                  progress = null;
                                  errorText = err.toString();
                                });
                              }
                            }
                          },
                    child: Text(l10n.createAssignmentButton),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 350), () {
      titleCtrl.dispose();
      instructionsCtrl.dispose();
      maxMarksCtrl.dispose();
    });
  }

  Future<void> _setStatus(
    BuildContext context,
    String id,
    String title,
    bool publish,
    AppLocalizations l10n,
  ) async {
    final repo = context.read<AcademicModulesRepository>();
    final confirmed = await showSaicConfirmDialog(
      context,
      title: title,
      message: publish
          ? 'Publish this assignment to students?'
          : 'Archive this assignment?',
      cancelLabel: l10n.cancelButton,
      confirmLabel: publish ? l10n.publishButton : l10n.archiveButton,
    );
    if (!confirmed || !context.mounted) return;
    try {
      if (publish) {
        await repo.publishTeacherAssignment(id);
      } else {
        await repo.archiveTeacherAssignment(id);
      }
      _assignmentsCubit.load();
    } catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              SaicApiError.message(err, fallback: 'Could not update status.'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _openSubmissionsSheet(
    BuildContext context,
    String assignmentId,
    String title,
    num maxMarks,
    AppLocalizations l10n,
  ) async {
    final repo = context.read<AcademicModulesRepository>();
    final launcher = context.read<DownloadLauncher>();
    List<Map<String, dynamic>> submissions;
    try {
      submissions = await repo.fetchTeacherAssignmentSubmissions(assignmentId);
    } catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              SaicApiError.message(
                err,
                fallback: 'Could not load submissions.',
              ),
            ),
          ),
        );
      }
      return;
    }
    if (!context.mounted) return;
    submissions = [
      ...submissions.where((s) => s['status'] != 'GRADED'),
      ...submissions.where((s) => s['status'] == 'GRADED'),
    ];

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.all(SaicSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$title — ${l10n.viewSubmissionsButton}',
              style: Theme.of(sheetCtx).textTheme.titleMedium,
            ),
            const SizedBox(height: SaicSpacing.sm),
            if (submissions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: SaicSpacing.md),
                child: Text(l10n.noSubmissionsBody),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: submissions.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (_, idx) {
                    final sub = submissions[idx];
                    final student =
                        sub['studentProfile'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final user =
                        student['user'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final subId = (sub['id'] as String?) ?? '';
                    final attachName =
                        (sub['attachmentFilename'] ?? sub['file_name'])
                            as String?;
                    final textContent =
                        (sub['textContent'] ?? sub['text_content']) as String?;
                    final existingMarks =
                        sub['marksAwarded'] ?? sub['marks_awarded'];
                    final existingFeedback = sub['feedback'] as String?;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (idx == 0 ||
                            (submissions[idx - 1]['status'] == 'GRADED') !=
                                (sub['status'] == 'GRADED')) ...[
                          const SizedBox(height: SaicSpacing.sm),
                          SaicSectionHeader(
                            title: sub['status'] == 'GRADED'
                                ? l10n.teacherReviewed
                                : l10n.pendingAssignmentsTitle,
                          ),
                        ],
                        SaicDetailHeading(
                          icon: Icons.assignment_outlined,
                          title:
                              '${user['fullName'] ?? sub['full_name'] ?? 'Student'} (${student['studentIdNumber'] ?? sub['student_id_number'] ?? ''})',
                          trailing: SaicStatusChip(
                            label: (sub['status'] as String?) ?? 'SUBMITTED',
                            tone: sub['status'] == 'GRADED'
                                ? SaicTone.success
                                : SaicTone.info,
                          ),
                        ),
                        if (textContent != null && textContent.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            textContent,
                            style: Theme.of(sheetCtx).textTheme.bodySmall,
                          ),
                        ],
                        if (attachName != null && attachName.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          TextButton.icon(
                            onPressed: () async {
                              try {
                                final dl = await repo.fetchSubmissionDownload(
                                  subId,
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
                            label: Text(attachName),
                          ),
                        ],
                        Wrap(
                          spacing: SaicSpacing.sm,
                          runSpacing: SaicSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              existingMarks != null
                                  ? 'Marks: $existingMarks / $maxMarks${existingFeedback != null ? ' • $existingFeedback' : ''}'
                                  : 'Not graded yet',
                              style: Theme.of(sheetCtx).textTheme.labelSmall,
                            ),
                            FilledButton(
                              onPressed: () async {
                                Navigator.of(sheetCtx).pop();
                                await _openGradeDialog(
                                  context,
                                  subId,
                                  maxMarks,
                                  l10n,
                                  initialMarks: existingMarks?.toString() ?? '',
                                  initialFeedback: existingFeedback ?? '',
                                );
                              },
                              child: Text(l10n.gradeSubmissionButton),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGradeDialog(
    BuildContext context,
    String submissionId,
    num maxMarks,
    AppLocalizations l10n, {
    String initialMarks = '',
    String initialFeedback = '',
  }) async {
    final repo = context.read<AcademicModulesRepository>();
    final marksCtrl = TextEditingController(text: initialMarks);
    final feedbackCtrl = TextEditingController(text: initialFeedback);
    String? errorText;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('${l10n.gradeSubmissionButton} (/$maxMarks)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  enabled: !saving,
                  controller: marksCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Marks (0 - $maxMarks)',
                  ),
                ),
                const SizedBox(height: SaicSpacing.xs),
                TextField(
                  enabled: !saving,
                  controller: feedbackCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Feedback (optional)',
                  ),
                ),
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
              onPressed: saving ? null : () => Navigator.of(dlgCtx).pop(),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final parsed = num.tryParse(marksCtrl.text.trim());
                      if (parsed == null || parsed < 0 || parsed > maxMarks) {
                        setDlgState(
                          () => errorText =
                              'Marks must be between 0 and $maxMarks.',
                        );
                        return;
                      }
                      setDlgState(() {
                        saving = true;
                        errorText = null;
                      });
                      final confirmed = await showSaicConfirmDialog(
                        ctx,
                        title: l10n.gradeSubmissionButton,
                        message: 'Save $parsed / $maxMarks marks?',
                        cancelLabel: l10n.cancelButton,
                        confirmLabel: l10n.gradeSubmissionButton,
                      );
                      if (!dlgCtx.mounted) return;
                      if (!confirmed) {
                        setDlgState(() => saving = false);
                        return;
                      }
                      try {
                        await repo.gradeTeacherSubmission(
                              submissionId: submissionId,
                              marksAwarded: parsed,
                              feedback: feedbackCtrl.text.trim(),
                            );
                        _assignmentsCubit.load();
                        if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.submissionGradedMessage),
                            ),
                          );
                        }
                      } catch (err) {
                        if (ctx.mounted) {
                          setDlgState(() {
                            saving = false;
                            errorText = SaicApiError.message(
                              err,
                              fallback: 'Could not grade submission.',
                            );
                          });
                        }
                      }
                    },
              child: Text(saving ? '…' : l10n.gradeSubmissionButton),
            ),
          ],
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 350), () {
      marksCtrl.dispose();
      feedbackCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.teacherAssignmentsTitle),
        actions: [
          BlocBuilder<
            AsyncDataCubit<TeacherAssignmentsResponseDto>,
            AsyncDataState<TeacherAssignmentsResponseDto>
          >(
            bloc: _offeringsCubit,
            builder: (context, oState) => switch (oState) {
              AsyncSuccess<TeacherAssignmentsResponseDto>(:final data)
                  when data.assignments.isNotEmpty => IconButton(
                tooltip: l10n.createAssignmentButton,
                icon: const Icon(Icons.add),
                onPressed: () =>
                    _openCreateSheet(context, data.assignments, l10n),
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => Future.wait([
              _offeringsCubit.refresh(),
              _assignmentsCubit.refresh(),
            ]),
            child: BlocBuilder<
              AsyncDataCubit<List<Map<String, dynamic>>>,
              AsyncDataState<List<Map<String, dynamic>>>
            >(
              bloc: _assignmentsCubit,
              builder: (context, aState) => switch (aState) {
                AsyncSuccess<List<Map<String, dynamic>>>(data: final items) =>
                  () {
                if (items.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicEmptyState(
                        icon: Icons.assignment_outlined,
                        title: l10n.teacherAssignmentsTitle,
                        description: l10n.noAssignmentsBody,
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: SaicSpacing.xs),
                  itemBuilder: (ctx, idx) {
                    final item = items[idx];
                    final id = (item['id'] as String?) ?? '';
                    final title = (item['title'] as String?) ?? '';
                    final status = (item['status'] as String?) ?? 'DRAFT';
                    final rawMax = item['maxMarks'] ?? item['max_marks'];
                    final maxMarks = rawMax is num
                        ? rawMax
                        : (num.tryParse('${rawMax ?? ''}') ?? 0);
                    final dueAt =
                        (item['dueAtUtc'] ?? item['due_at'] ?? '') as String;
                    final offering =
                        item['subjectOffering'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final subject =
                        offering['subject'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final section =
                        offering['section'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final count =
                        item['_count'] as Map<String, dynamic>? ??
                        const <String, dynamic>{};
                    final subCount =
                        int.tryParse(
                          '${count['submissions'] ?? item['submission_count'] ?? 0}',
                        ) ??
                        0;

                    return SaicStaggeredEntrance(
                      index: idx,
                      child: SaicSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const SaicIconBadge(
                                  icon: Icons.assignment_outlined,
                                  size: 38,
                                  iconSize: 19,
                                ),
                                const SizedBox(width: SaicSpacing.sm),
                                Expanded(
                                  child: Text(
                                    '${subject['code'] ?? item['subject_code'] ?? ''} — $title',
                                    style: Theme.of(ctx).textTheme.titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(width: SaicSpacing.xs),
                                SaicStatusChip(
                                  label: status,
                                  tone: status == 'PUBLISHED'
                                      ? SaicTone.success
                                      : status == 'ARCHIVED'
                                      ? SaicTone.neutral
                                      : SaicTone.warning,
                                ),
                              ],
                            ),
                          const SizedBox(height: 4),
                          Text(
                            '${section['name'] ?? ''} • Max: $maxMarks • Due: ${dueAt.length >= 10 ? dueAt.substring(0, 10) : dueAt} • Submissions: $subCount',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                          const SizedBox(height: SaicSpacing.xs),
                          Wrap(
                            spacing: SaicSpacing.xs,
                            children: [
                              FilledButton.tonal(
                                onPressed: () => _openSubmissionsSheet(
                                  context,
                                  id,
                                  title,
                                  maxMarks,
                                  l10n,
                                ),
                                child: Text(
                                  '${l10n.viewSubmissionsButton} ($subCount)',
                                ),
                              ),
                              if (status == 'DRAFT')
                                OutlinedButton(
                                  onPressed: () => _setStatus(
                                    context,
                                    id,
                                    title,
                                    true,
                                    l10n,
                                  ),
                                  child: Text(l10n.publishButton),
                                ),
                              if (status != 'ARCHIVED')
                                OutlinedButton(
                                  onPressed: () => _setStatus(
                                    context,
                                    id,
                                    title,
                                    false,
                                    l10n,
                                  ),
                                  child: Text(l10n.archiveButton),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    );
                  },
                );
              }(),
                AsyncFailure<List<Map<String, dynamic>>>(:final message) =>
                  ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: _assignmentsCubit.load,
                      ),
                    ],
                  ),
                _ => const SaicLoadingView(),
              },
            ),
          ),
        ),
      ),
    );
  }
}
