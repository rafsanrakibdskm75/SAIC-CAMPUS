import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../academic_modules/presentation/document_file_picker.dart';
import '../../authentication/application/auth_controller.dart';
import 'teacher_home_screen.dart';
import '../../../core/widgets/saic_app_bar.dart';

final teacherMaterialsProvider = FutureProvider<List<StudyMaterialDto>>((
  ref,
) async {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.read(academicModulesRepositoryProvider).fetchTeacherMaterials();
}, retry: (retryCount, error) => null);

class TeacherMaterialsScreen extends ConsumerStatefulWidget {
  const TeacherMaterialsScreen({super.key});

  @override
  ConsumerState<TeacherMaterialsScreen> createState() =>
      _TeacherMaterialsScreenState();
}

class _TeacherMaterialsScreenState
    extends ConsumerState<TeacherMaterialsScreen> {
  String? _selectedOfferingId;

  Future<void> _openUploadSheet(
    BuildContext context,
    List<TeacherAssignmentItemDto> assignments,
    AppLocalizations l10n,
  ) async {
    if (assignments.isEmpty) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String offeringId = _selectedOfferingId ?? assignments.first.id;
    String status = 'PUBLISHED';
    PickedAcademicDocument? pickedFile;
    String? errorText;
    bool uploading = false;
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
                  SaicFormSection(
                    title: l10n.uploadMaterialButton,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: offeringId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Subject Offering',
                          ),
                          items: assignments
                              .map(
                                (a) => DropdownMenuItem<String>(
                                  value: a.id,
                                  child: Text(
                                    '${a.subjectCode} • ${a.sectionName}',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: uploading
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
                          enabled: !uploading,
                          decoration: const InputDecoration(labelText: 'Title'),
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                        TextField(
                          controller: descCtrl,
                          enabled: !uploading,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Description (optional)',
                          ),
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                        DropdownButtonFormField<String>(
                          initialValue: status,
                          decoration: const InputDecoration(
                            labelText: 'Status',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'PUBLISHED',
                              child: Text('PUBLISHED'),
                            ),
                            DropdownMenuItem(
                              value: 'DRAFT',
                              child: Text('DRAFT'),
                            ),
                          ],
                          onChanged: uploading
                              ? null
                              : (val) {
                                  if (val != null) {
                                    setSheetState(() => status = val);
                                  }
                                },
                        ),
                      ],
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
                                  setSheetState(() => errorText = null);
                                  try {
                                    final doc = await ref.read(
                                      academicDocumentPickerProvider,
                                    )();
                                    if (doc != null && ctx.mounted) {
                                      setSheetState(() => pickedFile = doc);
                                    }
                                  } catch (err) {
                                    if (ctx.mounted) {
                                      setSheetState(
                                        () => errorText = err.toString(),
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
                      if (pickedFile != null && !uploading) ...[
                        const SizedBox(width: SaicSpacing.xs),
                        IconButton(
                          tooltip: l10n.cancelButton,
                          onPressed: () =>
                              setSheetState(() => pickedFile = null),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    l10n.academicFileRequirements,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  if (uploading) ...[
                    const SizedBox(height: SaicSpacing.xs),
                    LinearProgressIndicator(value: progress),
                    if (progress != null)
                      Text('${(progress! * 100).clamp(0, 100).round()}%'),
                  ],
                  if (errorText != null) ...[
                    const SizedBox(height: SaicSpacing.xs),
                    SaicInlineFeedback(
                      message: errorText!,
                      tone: SaicTone.danger,
                    ),
                  ],
                  const SizedBox(height: SaicSpacing.sm),
                  FilledButton(
                    onPressed: uploading
                        ? null
                        : () async {
                            if (titleCtrl.text.trim().isEmpty) {
                              setSheetState(
                                () => errorText = 'Title is required.',
                              );
                              return;
                            }
                            if (pickedFile == null) {
                              setSheetState(
                                () => errorText =
                                    'Please attach a supported file.',
                              );
                              return;
                            }
                            setSheetState(() {
                              uploading = true;
                              errorText = null;
                              progress = 0;
                            });
                            try {
                              await ref
                                  .read(academicModulesRepositoryProvider)
                                  .uploadTeacherMaterial(
                                    subjectOfferingId: offeringId,
                                    title: titleCtrl.text.trim(),
                                    description: descCtrl.text.trim(),
                                    status: status,
                                    fileBytes: pickedFile!.bytes,
                                    filename: pickedFile!.filename,
                                    onSendProgress: (sent, total) {
                                      if (total > 0 && ctx.mounted) {
                                        setSheetState(
                                          () => progress = sent / total,
                                        );
                                      }
                                    },
                                  );
                              ref.invalidate(teacherMaterialsProvider);
                              if (sheetCtx.mounted) {
                                Navigator.of(sheetCtx).pop();
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(l10n.materialUploadedMessage),
                                  ),
                                );
                              }
                            } catch (err) {
                              if (ctx.mounted) {
                                setSheetState(() {
                                  uploading = false;
                                  progress = null;
                                  errorText = err.toString();
                                });
                              }
                            }
                          },
                    child: Text(l10n.uploadMaterialButton),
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
      descCtrl.dispose();
    });
  }

  Future<void> _changeStatus(
    StudyMaterialDto material,
    String nextStatus,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showSaicConfirmDialog(
      context,
      title: material.title,
      message: 'Change status from ${material.status} to $nextStatus?',
      cancelLabel: l10n.cancelButton,
      confirmLabel: nextStatus,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref
          .read(academicModulesRepositoryProvider)
          .updateTeacherMaterialStatus(
            materialId: material.id,
            status: nextStatus,
          );
      ref.invalidate(teacherMaterialsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.materialStatusUpdatedMessage)),
        );
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final assignmentsAsync = ref.watch(teacherAssignmentsProvider);
    final materialsAsync = ref.watch(teacherMaterialsProvider);

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.teacherMaterialsTitle),
        actions: [
          assignmentsAsync.maybeWhen(
            data: (data) => data.assignments.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: l10n.uploadMaterialButton,
                    icon: const Icon(Icons.upload_file),
                    onPressed: () =>
                        _openUploadSheet(context, data.assignments, l10n),
                  ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(teacherMaterialsProvider);
              await ref.read(teacherMaterialsProvider.future);
            },
            child: materialsAsync.when(
              data: (items) {
                final offerings =
                    assignmentsAsync.asData?.value.assignments ??
                    const <TeacherAssignmentItemDto>[];
                final filtered = _selectedOfferingId == null
                    ? items
                    : items
                          .where(
                            (m) => m.subjectOfferingId == _selectedOfferingId,
                          )
                          .toList();

                return ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: [
                    if (offerings.isNotEmpty) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: Text(l10n.allSubjectsFilter),
                              selected: _selectedOfferingId == null,
                              onSelected: (_) =>
                                  setState(() => _selectedOfferingId = null),
                            ),
                            const SizedBox(width: SaicSpacing.xs),
                            ...offerings.map(
                              (o) => Padding(
                                padding: const EdgeInsets.only(
                                  right: SaicSpacing.xs,
                                ),
                                child: ChoiceChip(
                                  label: Text(
                                    '${o.subjectCode} (${o.sectionName})',
                                  ),
                                  selected: _selectedOfferingId == o.id,
                                  onSelected: (_) => setState(
                                    () => _selectedOfferingId = o.id,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: SaicSpacing.md),
                    ],
                    if (filtered.isEmpty)
                      SaicEmptyState(
                        icon: Icons.menu_book_outlined,
                        title: l10n.teacherMaterialsTitle,
                        description: l10n.materialsEmptyTitle,
                      )
                    else
                      ...filtered.map(
                        (mat) => Padding(
                          padding: const EdgeInsets.only(
                            bottom: SaicSpacing.xs,
                          ),
                          child: SaicSurfaceCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        mat.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    SaicStatusChip(
                                      label: mat.status,
                                      tone: mat.status == 'PUBLISHED'
                                          ? SaicTone.success
                                          : mat.status == 'ARCHIVED'
                                          ? SaicTone.neutral
                                          : SaicTone.warning,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${mat.subjectCode} • ${mat.originalFilename} (${(mat.sizeBytes / 1024).ceil()} KB)',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (mat.description != null &&
                                    mat.description!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    mat.description!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                                const SizedBox(height: SaicSpacing.xs),
                                Wrap(
                                  spacing: SaicSpacing.xs,
                                  children: [
                                    if (mat.status != 'PUBLISHED')
                                      OutlinedButton(
                                        onPressed: () => _changeStatus(
                                          mat,
                                          'PUBLISHED',
                                          l10n,
                                        ),
                                        child: Text(l10n.publishButton),
                                      ),
                                    if (mat.status != 'DRAFT')
                                      OutlinedButton(
                                        onPressed: () =>
                                            _changeStatus(mat, 'DRAFT', l10n),
                                        child: const Text('DRAFT'),
                                      ),
                                    if (mat.status != 'ARCHIVED')
                                      OutlinedButton(
                                        onPressed: () => _changeStatus(
                                          mat,
                                          'ARCHIVED',
                                          l10n,
                                        ),
                                        child: Text(l10n.archiveButton),
                                      ),
                                  ],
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
              error: (err, _) => ListView(
                padding: const EdgeInsets.all(SaicSpacing.md),
                children: [
                  SaicErrorState(
                    message: err.toString(),
                    retryLabel: l10n.retryButton,
                    onRetry: () => ref.invalidate(teacherMaterialsProvider),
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
