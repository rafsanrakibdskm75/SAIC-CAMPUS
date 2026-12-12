import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/permissions/app_role.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../authentication/data/auth_repository.dart';
import 'teacher_home_screen.dart';

final _sectionRosterProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, sectionId) async {
      return ref
          .read(authRepositoryProvider)
          .fetchTeacherClassRoster(sectionId);
    }, retry: (retryCount, error) => null);

class TeacherClassesScreen extends ConsumerWidget {
  const TeacherClassesScreen({super.key});

  void _openClassDetails(BuildContext context, TeacherAssignmentItemDto item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollController) => _TeacherClassDetailsSheet(
          item: item,
          scrollController: scrollController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final assignmentsAsync = ref.watch(teacherAssignmentsProvider);

    return Scaffold(
      appBar: SaicPortalAppBar(
        title: l10n.teacherMyClassesTitle,
        fullName: authState.user?.fullName,
        onProfilePressed: () => context.go('/teacher/profile'),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(teacherAssignmentsProvider.future),
          child: assignmentsAsync.when(
            data: (data) {
              if (data.assignments.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: [
                    SaicEmptyState(
                      icon: Icons.class_outlined,
                      title: l10n.assignedClassesTitle,
                      description: l10n.noClassesAssigned,
                    ),
                  ],
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(SaicSpacing.md),
                itemCount: data.assignments.length,
                separatorBuilder: (ctx, i) =>
                    const SizedBox(height: SaicSpacing.xs),
                itemBuilder: (context, index) {
                  final item = data.assignments[index];
                  return SaicStaggeredEntrance(
                    index: index,
                    child: SaicSurfaceCard(
                      onTap: () => _openClassDetails(context, item),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SaicIconBadge(icon: Icons.class_outlined),
                          const SizedBox(width: SaicSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${item.subjectCode} — ${item.subjectName}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: SaicSpacing.xs),
                                    SaicStatusChip(
                                      label: item.termName,
                                      tone: SaicTone.info,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: SaicSpacing.xs),
                                Text(
                                  [
                                    if (data.departmentName.isNotEmpty)
                                      data.departmentName,
                                    if (item.batchName.isNotEmpty)
                                      item.batchName,
                                    item.sectionName,
                                  ].where((s) => s.isNotEmpty).join(' • '),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: SaicSpacing.xs),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    l10n.viewRosterLabel,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
                  onRetry: () => ref.invalidate(teacherAssignmentsProvider),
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

class _TeacherClassDetailsSheet extends ConsumerStatefulWidget {
  const _TeacherClassDetailsSheet({
    required this.item,
    required this.scrollController,
  });

  final TeacherAssignmentItemDto item;
  final ScrollController scrollController;

  @override
  ConsumerState<_TeacherClassDetailsSheet> createState() =>
      _TeacherClassDetailsSheetState();
}

class _TeacherClassDetailsSheetState
    extends ConsumerState<_TeacherClassDetailsSheet> {
  final Map<String, String> _statuses = <String, String>{};
  DateTime _selectedDate = DateTime.now();
  bool _submitting = false;
  String? _feedback;

  Future<void> _submitAttendance(
    List<Map<String, dynamic>> students,
    AppLocalizations l10n,
  ) async {
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final confirmed = await showSaicConfirmDialog(
      context,
      title: l10n.markAttendanceTitle,
      message: '${widget.item.subjectCode} • $dateStr (${students.length})',
      cancelLabel: l10n.cancelButton,
      confirmLabel: l10n.submitAttendanceButton,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _submitting = true;
      _feedback = null;
    });

    try {
      final records = students
          .map(
            (s) => <String, dynamic>{
              'studentProfileId': s['studentProfileId'] as String,
              'status': _statuses[s['studentProfileId'] as String] ?? 'PRESENT',
            },
          )
          .toList();
      await ref
          .read(academicModulesRepositoryProvider)
          .submitTeacherAttendance(
            subjectOfferingId: widget.item.id,
            sessionDate: dateStr,
            records: records,
          );
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _feedback = l10n.attendanceSubmittedMessage;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _feedback = err.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(authControllerProvider).user;
    final canReadRoster =
        user?.permissions.contains(AppPermissions.attendanceRead) ?? false;
    final canMarkAttendance =
        user?.permissions.contains(AppPermissions.attendanceManage) ?? false;

    return Padding(
      padding: const EdgeInsets.all(SaicSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.item.subjectCode} — ${widget.item.subjectName}',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.item.sectionName} • ${widget.item.termName}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const Divider(height: SaicSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Text(
                  canMarkAttendance
                      ? l10n.markAttendanceTitle
                      : l10n.classDetailsTitle,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (canMarkAttendance)
                TextButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: DateTime(2024),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (picked != null && mounted) {
                      setState(() => _selectedDate = picked);
                    }
                  },
                  child: Text(DateFormat('yyyy-MM-dd').format(_selectedDate)),
                ),
            ],
          ),
          if (_feedback != null) ...[
            const SizedBox(height: SaicSpacing.xs),
            Text(_feedback!, style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: SaicSpacing.xs),
          Expanded(
            child: !canReadRoster
                ? Center(
                    child: SaicEmptyState(
                      icon: Icons.lock_outline,
                      title: l10n.classDetailsTitle,
                      description: l10n.rosterPermissionNotice,
                    ),
                  )
                : ref
                      .watch(_sectionRosterProvider(widget.item.sectionId))
                      .when(
                        data: (students) {
                          if (students.isEmpty) {
                            return Center(
                              child: SaicEmptyState(
                                icon: Icons.group_outlined,
                                title: l10n.verifiedStudentsLabel,
                                description: l10n.noEnrolledStudentsBody,
                              ),
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SaicStatusChip(
                                label:
                                    '${l10n.verifiedStudentsLabel}: ${students.length}',
                                tone: SaicTone.success,
                              ),
                              const SizedBox(height: SaicSpacing.xs),
                              Expanded(
                                child: ListView.separated(
                                  controller: widget.scrollController,
                                  itemCount: students.length,
                                  separatorBuilder: (ctx, i) =>
                                      const Divider(height: 1),
                                  itemBuilder: (_, i) {
                                    final s = students[i];
                                    final spId =
                                        s['studentProfileId'] as String? ?? '';
                                    final current =
                                        _statuses[spId] ?? 'PRESENT';
                                    return ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        (s['fullName'] as String?) ?? '',
                                      ),
                                      subtitle: Text(
                                        (s['studentIdNumber'] as String?) ?? '',
                                      ),
                                      trailing: canMarkAttendance
                                          ? DropdownButton<String>(
                                              value: current,
                                              items: const [
                                                DropdownMenuItem(
                                                  value: 'PRESENT',
                                                  child: Text('P'),
                                                ),
                                                DropdownMenuItem(
                                                  value: 'LATE',
                                                  child: Text('L'),
                                                ),
                                                DropdownMenuItem(
                                                  value: 'ABSENT',
                                                  child: Text('A'),
                                                ),
                                                DropdownMenuItem(
                                                  value: 'EXCUSED',
                                                  child: Text('E'),
                                                ),
                                              ],
                                              onChanged: (next) {
                                                if (next != null) {
                                                  setState(
                                                    () =>
                                                        _statuses[spId] = next,
                                                  );
                                                }
                                              },
                                            )
                                          : null,
                                    );
                                  },
                                ),
                              ),
                              if (canMarkAttendance) ...[
                                const SizedBox(height: SaicSpacing.sm),
                                FilledButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => _submitAttendance(students, l10n),
                                  child: Text(l10n.submitAttendanceButton),
                                ),
                              ],
                            ],
                          );
                        },
                        loading: () => const SaicLoadingView(),
                        error: (err, _) => SaicErrorState(
                          message: err.toString(),
                          retryLabel: l10n.retryButton,
                          onRetry: () => ref.invalidate(
                            _sectionRosterProvider(widget.item.sectionId),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
