import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/data/auth_repository.dart';
import '../../notifications/application/notifications_bloc.dart';

enum _RoutineViewMode { daily, weekly }

String _weekdayEnumFor(DateTime dt) {
  switch (dt.weekday) {
    case DateTime.saturday:
      return 'SATURDAY';
    case DateTime.sunday:
      return 'SUNDAY';
    case DateTime.monday:
      return 'MONDAY';
    case DateTime.tuesday:
      return 'TUESDAY';
    case DateTime.wednesday:
      return 'WEDNESDAY';
    case DateTime.thursday:
      return 'THURSDAY';
    default:
      return 'FRIDAY';
  }
}

class RoutineScreen extends StatefulWidget {
  const RoutineScreen({super.key, required this.isTeacher});

  final bool isTeacher;

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  late final AsyncDataCubit<CachedResourceResult<List<RoutineEntryDto>>>
  _routineCubit;
  AsyncDataCubit<StudentAcademicOverviewDto>? _studentOverviewCubit;
  AsyncDataCubit<TeacherAssignmentsResponseDto>? _teacherAssignmentsCubit;

  _RoutineViewMode _mode = _RoutineViewMode.daily;
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    final modulesRepo = context.read<AcademicModulesRepository>();
    final authRepo = context.read<AuthRepository>();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';

    _routineCubit = AsyncDataCubit(
      () async {
        if (widget.isTeacher) {
          final items = await modulesRepo.fetchTeacherRoutine();
          return CachedResourceResult<List<RoutineEntryDto>>(data: items);
        }
        return modulesRepo.fetchStudentRoutineCached(userId);
      },
      isFromCacheResolver: (r) => r.isFromCache,
      fallbackErrorMessage: 'Unable to load routine.',
    );

    if (widget.isTeacher) {
      _teacherAssignmentsCubit = AsyncDataCubit(
        authRepo.fetchTeacherAssignments,
        fallbackErrorMessage: 'Unable to load assigned subjects.',
      );
    } else {
      _studentOverviewCubit = AsyncDataCubit(
        authRepo.fetchStudentAcademicOverview,
        fallbackErrorMessage: 'Unable to load enrolled subjects.',
      );
    }
  }

  @override
  void dispose() {
    _routineCubit.close();
    _studentOverviewCubit?.close();
    _teacherAssignmentsCubit?.close();
    super.dispose();
  }

  void _shiftDate(int days) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: days));
    });
  }

  void _resetToday() {
    setState(() {
      _selectedDate = DateTime.now();
    });
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) setState(() => _selectedDate = date);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final localeCode = Localizations.localeOf(context).languageCode;
    final formattedDate = DateFormat(
      'EEE, d MMM yyyy',
      localeCode,
    ).format(_selectedDate);
    final profileRoute = widget.isTeacher
        ? '/teacher/profile'
        : '/student/profile';
    final selectedWeekday = _weekdayEnumFor(_selectedDate);
    final todayWeekday = _weekdayEnumFor(DateTime.now());
    final bottomDockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;

    final unreadCount = context.select(
      (NotificationsBloc bloc) => bloc.state.unreadCount,
    );
    return Scaffold(
      appBar: SaicPortalAppBar(
        title: l10n.routineTabLabel,
        fullName: user?.fullName,
        avatarUrl: user?.avatarUrl,
        unreadNotificationsCount: unreadCount,
        onNotificationsPressed: () => context.push(
          widget.isTeacher ? '/teacher/notifications' : '/student/notifications',
        ),
        onProfilePressed: widget.isTeacher
            ? () => context.go(profileRoute)
            : () => RoleShellScope.maybeOf(context)?.openProfileDrawer?.call(),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () => Future.wait([
              _routineCubit.refresh(),
              if (widget.isTeacher)
                _teacherAssignmentsCubit!.refresh()
              else
                _studentOverviewCubit!.refresh(),
            ]),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                SaicSpacing.md,
                SaicSpacing.md,
                SaicSpacing.md,
                SaicSpacing.md + bottomDockClearance,
              ),
              children: [
                SegmentedButton<_RoutineViewMode>(
                  segments: [
                    ButtonSegment<_RoutineViewMode>(
                      value: _RoutineViewMode.daily,
                      icon: const Icon(Icons.today_outlined),
                      label: Text(l10n.dailyViewLabel),
                    ),
                    ButtonSegment<_RoutineViewMode>(
                      value: _RoutineViewMode.weekly,
                      icon: const Icon(Icons.view_week_outlined),
                      label: Text(l10n.weeklyViewLabel),
                    ),
                  ],
                  selected: <_RoutineViewMode>{_mode},
                  onSelectionChanged: (selection) {
                    setState(() => _mode = selection.first);
                  },
                ),
                const SizedBox(height: SaicSpacing.sm),

                SaicSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SaicSpacing.xs,
                    vertical: SaicSpacing.xxs,
                  ),
                  child: Column(
                    children: [
                      Tooltip(
                        message: l10n.studentSelectDate,
                        child: TextButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_month_outlined),
                          label: Text(
                            formattedDate,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      Text(
                        AppConfig.defaultTimezone,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .previousPageTooltip,
                            onPressed: () => _shiftDate(
                              _mode == _RoutineViewMode.daily ? -1 : -7,
                            ),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          TextButton(
                            onPressed: _resetToday,
                            child: Text(l10n.todayButtonLabel),
                          ),
                          IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .nextPageTooltip,
                            onPressed: () => _shiftDate(
                              _mode == _RoutineViewMode.daily ? 1 : 7,
                            ),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: SaicSpacing.md),

                AnimatedSwitcher(
                  duration: SaicMotion.duration(context, SaicMotion.fast),
                  switchInCurve: SaicMotion.standardCurve,
                  switchOutCurve: Curves.easeInCubic,
                  child: KeyedSubtree(
                    key: ValueKey<String>('${_mode.name}-$selectedWeekday'),
                    child: BlocBuilder<
                      AsyncDataCubit<CachedResourceResult<List<RoutineEntryDto>>>,
                      AsyncDataState<CachedResourceResult<List<RoutineEntryDto>>>
                    >(
                      bloc: _routineCubit,
                      builder: (context, rState) => switch (rState) {
                        AsyncSuccess<CachedResourceResult<List<RoutineEntryDto>>>(
                          data: final result,
                        ) => () {
                        final entries = result.data;
                        final selectedDateIso = DateFormat('yyyy-MM-dd')
                            .format(_selectedDate);
                        final visible = _mode == _RoutineViewMode.daily
                            ? entries
                                  .where((e) => e.weekday == selectedWeekday)
                                  .toList()
                            : entries;

                        if (visible.isEmpty) {
                          return Column(
                            children: [
                              if (result.isFromCache) ...[
                                SaicSurfaceCard(
                                  child: Text(
                                    l10n.offlineCachedBanner,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                                const SizedBox(height: SaicSpacing.sm),
                              ],
                              SaicEmptyState(
                                icon: Icons.event_note_outlined,
                                title: l10n.routineEmptyTitle,
                                description: widget.isTeacher
                                    ? l10n.teacherRoutineEmptyBody
                                    : l10n.routineEmptyBody,
                              ),
                            ],
                          );
                        }

                        return Column(
                          children: [
                            if (result.isFromCache) ...[
                              SaicSurfaceCard(
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.cloud_off_outlined,
                                      size: 16,
                                    ),
                                    const SizedBox(width: SaicSpacing.xs),
                                    Expanded(
                                      child: Text(
                                        l10n.offlineCachedBanner,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: SaicSpacing.sm),
                            ],
                            ...visible.map((entry) {
                              RoutineExceptionDto? activeException;
                              if (_mode == _RoutineViewMode.daily) {
                                for (final ex in entry.exceptions) {
                                  if (ex.exceptionDate.startsWith(
                                    selectedDateIso,
                                  )) {
                                    activeException = ex;
                                    break;
                                  }
                                }
                              } else if (entry.exceptions.isNotEmpty) {
                                activeException = entry.exceptions.first;
                              }

                              final isCancelled =
                                  activeException?.type == 'CANCELLED';
                              final isRescheduled =
                                  activeException?.type == 'RESCHEDULED';
                              final displayTime =
                                  isRescheduled &&
                                      activeException?.overrideStartTime != null
                                  ? '${activeException!.overrideStartTime} – ${activeException.overrideEndTime ?? entry.endTime}'
                                  : '${entry.startTime} – ${entry.endTime}';
                              final displayRoom =
                                  isRescheduled &&
                                      activeException?.overrideRoom != null &&
                                      activeException!.overrideRoom!.isNotEmpty
                                  ? activeException.overrideRoom!
                                  : entry.room;

                              return Padding(
                                padding: const EdgeInsets.only(
                                  bottom: SaicSpacing.xs,
                                ),
                                child: SaicSurfaceCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: SaicSpacing.xs,
                                        runSpacing: SaicSpacing.xxs,
                                        children: [
                                          SaicStatusChip(
                                            label: displayTime,
                                            tone: isCancelled
                                                ? SaicTone.danger
                                                : isRescheduled
                                                ? SaicTone.warning
                                                : entry.weekday == todayWeekday
                                                ? SaicTone.success
                                                : SaicTone.info,
                                          ),
                                          SaicStatusChip(label: entry.weekday),
                                          if (isCancelled)
                                            SaicStatusChip(
                                              label: l10n.classCancelledLabel,
                                              tone: SaicTone.danger,
                                            ),
                                          if (isRescheduled)
                                            SaicStatusChip(
                                              label: l10n.classRescheduledLabel,
                                              tone: SaicTone.warning,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: SaicSpacing.xs),
                                      Text(
                                        '${entry.subjectCode} — ${entry.subjectName}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              decoration: isCancelled
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$displayRoom • ${widget.isTeacher ? entry.sectionName : entry.teacherName}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                      if (activeException != null &&
                                          activeException.reason != null &&
                                          activeException
                                              .reason!
                                              .isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          '${activeException.exceptionDate.length >= 10 ? activeException.exceptionDate.substring(0, 10) : activeException.exceptionDate}: ${activeException.reason}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        );
                      }(),
                        AsyncFailure<CachedResourceResult<List<RoutineEntryDto>>>(
                          :final message,
                        ) => SaicErrorState(
                          message: message,
                          retryLabel: l10n.retryButton,
                          onRetry: _routineCubit.load,
                        ),
                        _ => const SaicLoadingView(),
                      },
                    ),
                  ),
                ),
                const SizedBox(height: SaicSpacing.lg),

                SaicSectionHeader(
                  title: widget.isTeacher
                      ? l10n.assignedSubjectsCountLabel
                      : l10n.enrolledSubjectsTitle,
                ),
                const SizedBox(height: SaicSpacing.xs),
                if (widget.isTeacher)
                  BlocBuilder<
                    AsyncDataCubit<TeacherAssignmentsResponseDto>,
                    AsyncDataState<TeacherAssignmentsResponseDto>
                  >(
                    bloc: _teacherAssignmentsCubit,
                    builder: (context, tState) => switch (tState) {
                      AsyncSuccess<TeacherAssignmentsResponseDto>(
                        :final data,
                      ) => data.assignments.isEmpty
                          ? SaicSurfaceCard(child: Text(l10n.noClassesAssigned))
                          : Column(
                              children: data.assignments
                                  .map(
                                    (a) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: SaicSpacing.xs,
                                      ),
                                      child: SaicSurfaceCard(
                                        child: ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          title: Text(
                                            '${a.subjectCode} — ${a.subjectName}',
                                          ),
                                          subtitle: Text(
                                            '${a.sectionName} • ${a.termName}',
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                      AsyncFailure<TeacherAssignmentsResponseDto>(
                        :final message,
                      ) => SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: () => _teacherAssignmentsCubit?.load(),
                      ),
                      _ => const SaicLoadingView(),
                    },
                  )
                else
                  BlocBuilder<
                    AsyncDataCubit<StudentAcademicOverviewDto>,
                    AsyncDataState<StudentAcademicOverviewDto>
                  >(
                    bloc: _studentOverviewCubit,
                    builder: (context, oState) => switch (oState) {
                      AsyncSuccess<StudentAcademicOverviewDto>(
                        data: final overview,
                      ) => overview.subjectOfferings.isEmpty
                          ? SaicSurfaceCard(
                              child: Text(l10n.noEnrolledSubjectsBody),
                            )
                          : Column(
                              children: overview.subjectOfferings
                                  .map(
                                    (s) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: SaicSpacing.xs,
                                      ),
                                      child: SaicSurfaceCard(
                                        child: ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          title: Text(
                                            '${s.subjectCode} — ${s.subjectName}',
                                          ),
                                          subtitle: Text(
                                            '${overview.sectionName} • ${overview.termName}',
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                      AsyncFailure<StudentAcademicOverviewDto>(
                        :final message,
                      ) => SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: () => _studentOverviewCubit?.load(),
                      ),
                      _ => const SaicLoadingView(),
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
