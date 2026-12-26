import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/permissions/app_role.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/data/auth_repository.dart';

class TeacherClassesScreen extends StatefulWidget {
  const TeacherClassesScreen({super.key});

  @override
  State<TeacherClassesScreen> createState() => _TeacherClassesScreenState();
}

class _TeacherClassesScreenState extends State<TeacherClassesScreen> {
  late final AsyncDataCubit<TeacherAssignmentsResponseDto> _cubit;

  @override
  void initState() {
    super.initState();
    final repo = context.read<AuthRepository>();
    _cubit = AsyncDataCubit(
      repo.fetchTeacherAssignments,
      fallbackErrorMessage: 'Unable to load assigned classes.',
    );
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final dockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;

    return Scaffold(
      appBar: SaicPortalAppBar(
        title: l10n.teacherMyClassesTitle,
        fullName: user?.fullName,
        onProfilePressed: () => context.go('/teacher/profile'),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _cubit.refresh,
            child: BlocBuilder<
              AsyncDataCubit<TeacherAssignmentsResponseDto>,
              AsyncDataState<TeacherAssignmentsResponseDto>
            >(
              bloc: _cubit,
              builder: (context, state) => switch (state) {
                AsyncSuccess<TeacherAssignmentsResponseDto>(:final data) =>
                  data.assignments.isEmpty
                      ? ListView(
                          padding: EdgeInsets.fromLTRB(
                            SaicSpacing.md,
                            SaicSpacing.md,
                            SaicSpacing.md,
                            SaicSpacing.lg + dockClearance,
                          ),
                          children: [
                            SaicEmptyState(
                              icon: Icons.class_outlined,
                              title: l10n.assignedClassesTitle,
                              description: l10n.noClassesAssigned,
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            SaicSpacing.md,
                            SaicSpacing.md,
                            SaicSpacing.md,
                            SaicSpacing.lg + dockClearance,
                          ),
                          itemCount: data.assignments.length,
                          separatorBuilder: (ctx, i) =>
                              const SizedBox(height: SaicSpacing.xs),
                          itemBuilder: (context, index) {
                            final item = data.assignments[index];
                            return SaicStaggeredEntrance(
                              index: index,
                              child: SaicSurfaceCard(
                                onTap: () => _openClassDetails(context, item),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    SaicDetailHeading(
                                      icon: Icons.class_outlined,
                                      title:
                                          '${item.subjectCode} — ${item.subjectName}',
                                      subtitle: [
                                        if (data.departmentName.isNotEmpty)
                                          data.departmentName,
                                        if (item.batchName.isNotEmpty)
                                          item.batchName,
                                        item.sectionName,
                                      ]
                                          .where((s) => s.isNotEmpty)
                                          .join(' • '),
                                      trailing: SaicStatusChip(
                                        label: item.termName,
                                        tone: SaicTone.info,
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
                            );
                          },
                        ),
                AsyncFailure<TeacherAssignmentsResponseDto>(:final message) =>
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
                _ => const SaicLoadingView(),
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TeacherClassDetailsSheet extends StatefulWidget {
  const _TeacherClassDetailsSheet({
    required this.item,
    required this.scrollController,
  });

  final TeacherAssignmentItemDto item;
  final ScrollController scrollController;

  @override
  State<_TeacherClassDetailsSheet> createState() =>
      _TeacherClassDetailsSheetState();
}

class _TeacherClassDetailsSheetState extends State<_TeacherClassDetailsSheet> {
  final Map<String, String> _statuses = <String, String>{};
  AsyncDataCubit<List<Map<String, dynamic>>>? _rosterCubit;
  DateTime _selectedDate = DateTime.now();
  bool _submitting = false;
  String? _feedback;
  bool _feedbackError = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthBloc>().state.user;
    final canReadRoster =
        user?.permissions.contains(AppPermissions.attendanceRead) ?? false;
    if (canReadRoster) {
      final authRepo = context.read<AuthRepository>();
      _rosterCubit = AsyncDataCubit(
        () => authRepo.fetchTeacherClassRoster(widget.item.sectionId),
        fallbackErrorMessage: 'Unable to load class roster.',
      );
    }
  }

  @override
  void dispose() {
    _rosterCubit?.close();
    super.dispose();
  }

  Future<void> _submitAttendance(
    List<Map<String, dynamic>> students,
    AppLocalizations l10n,
  ) async {
    if (_submitting || _saved) return;
    setState(() => _submitting = true);
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final confirmed = await showSaicConfirmDialog(
      context,
      title: l10n.markAttendanceTitle,
      message: '${widget.item.subjectCode} • $dateStr (${students.length})',
      cancelLabel: l10n.cancelButton,
      confirmLabel: l10n.submitAttendanceButton,
    );
    if (!mounted) return;
    if (!confirmed) {
      setState(() => _submitting = false);
      return;
    }

    setState(() {
      _submitting = true;
      _feedback = null;
    });

    try {
      final records = students
          .map(
            (s) => <String, dynamic>{
              'studentProfileId':
                  (s['studentProfileId'] ?? s['student_profile_id']) as String,
              'status':
                  _statuses[(s['studentProfileId'] ?? s['student_profile_id'])
                      as String] ??
                  'PRESENT',
            },
          )
          .toList();
      await context.read<AcademicModulesRepository>()
          .submitTeacherAttendance(
            subjectOfferingId: widget.item.id,
            sessionDate: dateStr,
            records: records,
          );
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _feedback = l10n.attendanceSubmittedMessage;
        _feedbackError = false;
        _saved = true;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _feedback = SaicApiError.message(
          err,
          fallback: 'Could not submit attendance.',
        );
        _feedbackError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final canReadRoster =
        user?.permissions.contains(AppPermissions.attendanceRead) ?? false;
    final canMarkAttendance =
        user?.permissions.contains(AppPermissions.attendanceManage) ?? false;

    return CustomScrollView(
      controller: widget.scrollController,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            SaicSpacing.md,
            SaicSpacing.md,
            SaicSpacing.md,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SaicDetailHeading(
                  icon: Icons.class_outlined,
                  title:
                      '${widget.item.subjectCode} — ${widget.item.subjectName}',
                  subtitle:
                      '${widget.item.sectionName} • ${widget.item.termName}',
                ),
                const Divider(height: SaicSpacing.lg),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: SaicSpacing.sm,
                  children: [
                    Text(
                      canMarkAttendance
                          ? l10n.markAttendanceTitle
                          : l10n.classDetailsTitle,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (canMarkAttendance)
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _selectedDate,
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime.now().add(
                                    const Duration(days: 1),
                                  ),
                                );
                                if (picked != null &&
                                    mounted &&
                                    !DateUtils.isSameDay(
                                      picked,
                                      _selectedDate,
                                    )) {
                                  setState(() {
                                    _selectedDate = picked;
                                    _statuses.clear();
                                    _saved = false;
                                    _feedback = null;
                                  });
                                }
                              },
                        child: Text(
                          DateFormat('yyyy-MM-dd').format(_selectedDate),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: SaicSpacing.xs),
                const SizedBox(height: SaicSpacing.sm),
              ],
            ),
          ),
        ),
        if (!canReadRoster)
          SliverToBoxAdapter(
            child: SaicEmptyState(
              icon: Icons.lock_outline,
              title: l10n.classDetailsTitle,
              description: l10n.rosterPermissionNotice,
            ),
          )
        else if (_rosterCubit != null)
          BlocBuilder<
            AsyncDataCubit<List<Map<String, dynamic>>>,
            AsyncDataState<List<Map<String, dynamic>>>
          >(
            bloc: _rosterCubit,
            builder: (context, rState) => switch (rState) {
              AsyncFailure<List<Map<String, dynamic>>>(:final message) =>
                SliverToBoxAdapter(
                  child: SaicErrorState(
                    message: message,
                    retryLabel: l10n.retryButton,
                    onRetry: () => _rosterCubit?.load(),
                  ),
                ),
              AsyncSuccess<List<Map<String, dynamic>>>(data: final students) =>
                () {
              if (students.isEmpty) {
                return SliverToBoxAdapter(
                  child: SaicEmptyState(
                    icon: Icons.group_outlined,
                    title: l10n.verifiedStudentsLabel,
                    description: l10n.noEnrolledStudentsBody,
                  ),
                );
              }
              final labels = <String, String>{
                'PRESENT': l10n.studentPresent,
                'LATE': l10n.studentLate,
                'ABSENT': l10n.studentAbsent,
                'EXCUSED': l10n.studentExcused,
              };
              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: SaicSpacing.md),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: SaicStatusChip(
                        label:
                            '${l10n.verifiedStudentsLabel}: ${students.length}',
                        tone: SaicTone.success,
                      ),
                    ),
                    SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final student = students[index];
                        final id =
                            (student['studentProfileId'] ??
                                    student['student_profile_id'])
                                as String? ??
                            '';
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: SaicSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (student['fullName'] ??
                                        student['full_name'] ??
                                        '')
                                    as String,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                (student['studentIdNumber'] ??
                                        student['student_id_number'] ??
                                        '')
                                    as String,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (canMarkAttendance)
                                DropdownButton<String>(
                                  value: _statuses[id] ?? 'PRESENT',
                                  isExpanded: true,
                                  items: labels.entries
                                      .map(
                                        (e) => DropdownMenuItem(
                                          value: e.key,
                                          child: Text(e.value),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: _submitting
                                      ? null
                                      : (next) {
                                          if (next != null) {
                                            setState(() {
                                              _statuses[id] = next;
                                              _saved = false;
                                              _feedback = null;
                                            });
                                          }
                                        },
                                ),
                              const Divider(height: 1),
                            ],
                          ),
                        );
                      }, childCount: students.length),
                    ),
                    if (canMarkAttendance)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: SaicSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_feedback != null) ...[
                                SaicInlineFeedback(
                                  message: _feedback!,
                                  tone: _feedbackError
                                      ? SaicTone.danger
                                      : SaicTone.success,
                                ),
                                const SizedBox(height: SaicSpacing.xs),
                              ],
                              FilledButton(
                                onPressed: _submitting || _saved
                                    ? null
                                    : () => _submitAttendance(students, l10n),
                                child: Text(
                                  _submitting
                                      ? '…'
                                      : l10n.submitAttendanceButton,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              );
              }(),
              _ => const SliverToBoxAdapter(child: SaicLoadingView()),
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: SaicSpacing.md)),
      ],
    );
  }
}
