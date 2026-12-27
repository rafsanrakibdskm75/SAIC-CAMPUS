import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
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

enum _RoutineViewMode { daily, weekly }

const List<String> _orderedWeekdays = [
  'SUNDAY',
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
];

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

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _formatDisplayTime(String raw) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw.trim());
  if (match == null) return raw;
  final h24 = int.tryParse(match.group(1)!) ?? 0;
  final min = match.group(2)!;
  final period = h24 >= 12 ? 'PM' : 'AM';
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  return '${h12.toString().padLeft(2, '0')}:$min $period';
}

Color _dotColorForIndex(int index) {
  return switch (index % 4) {
    0 => SaicPalette.skyPrimary, // Cobalt Blue
    1 => SaicPalette.emerald, // Emerald
    2 => SaicPalette.violet, // Violet
    _ => SaicPalette.amberAccent, // Amber
  };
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
  late DateTime _visibleMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );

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

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(
        _visibleMonth.year,
        _visibleMonth.month + delta,
      );
    });
  }

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = date;
      _visibleMonth = DateTime(date.year, date.month);
    });
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) {
      _selectDate(date);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final localeCode = Localizations.localeOf(context).languageCode;
    final selectedWeekday = _weekdayEnumFor(_selectedDate);
    final isTodaySelected = _isSameDay(_selectedDate, DateTime.now());
    final bottomDockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.routineTabLabel),
        actions: [
          IconButton(
            tooltip: _mode == _RoutineViewMode.daily
                ? l10n.weeklyViewLabel
                : l10n.dailyViewLabel,
            onPressed: () {
              setState(() {
                _mode = _mode == _RoutineViewMode.daily
                    ? _RoutineViewMode.weekly
                    : _RoutineViewMode.daily;
              });
            },
            icon: Icon(
              _mode == _RoutineViewMode.daily
                  ? Icons.view_week_outlined
                  : Icons.today_outlined,
            ),
          ),
        ],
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
                SaicSpacing.sm,
                SaicSpacing.md,
                SaicSpacing.md + bottomDockClearance,
              ),
              children: [
                BlocBuilder<
                  AsyncDataCubit<CachedResourceResult<List<RoutineEntryDto>>>,
                  AsyncDataState<CachedResourceResult<List<RoutineEntryDto>>>
                >(
                  bloc: _routineCubit,
                  builder: (context, rState) {
                    final allEntries = switch (rState) {
                      AsyncSuccess<CachedResourceResult<List<RoutineEntryDto>>>(
                        data: final result,
                      ) =>
                        result.data,
                      _ => const <RoutineEntryDto>[],
                    };
                    final activeWeekdays = allEntries
                        .map((e) => e.weekday)
                        .toSet();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_mode == _RoutineViewMode.daily) ...[
                          _MonthCalendarCard(
                            visibleMonth: _visibleMonth,
                            selectedDate: _selectedDate,
                            localeCode: localeCode,
                            activeWeekdays: activeWeekdays,
                            selectDateTooltip: l10n.studentSelectDate,
                            onSelectDate: _selectDate,
                            onPreviousMonth: () => _shiftMonth(-1),
                            onNextMonth: () => _shiftMonth(1),
                            onPickDate: _pickDate,
                          ),
                          const SizedBox(height: SaicSpacing.md),
                        ],

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _mode == _RoutineViewMode.weekly
                                    ? l10n.weeklyViewLabel
                                    : (isTodaySelected
                                          ? "Today's Classes"
                                          : "${DateFormat('EEEE', localeCode).format(_selectedDate)} Classes"),
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _mode = _mode == _RoutineViewMode.daily
                                      ? _RoutineViewMode.weekly
                                      : _RoutineViewMode.daily;
                                });
                              },
                              child: Text(
                                _mode == _RoutineViewMode.daily
                                    ? 'View All →'
                                    : '${l10n.dailyViewLabel} →',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: SaicSpacing.xs),

                        AnimatedSwitcher(
                          duration: SaicMotion.duration(
                            context,
                            SaicMotion.fast,
                          ),
                          switchInCurve: SaicMotion.standardCurve,
                          switchOutCurve: Curves.easeInCubic,
                          child: KeyedSubtree(
                            key: ValueKey<String>(
                              '${_mode.name}-${_selectedDate.toIso8601String().substring(0, 10)}',
                            ),
                            child: switch (rState) {
                              AsyncSuccess<
                                CachedResourceResult<List<RoutineEntryDto>>
                              >(data: final result) =>
                                _mode == _RoutineViewMode.daily
                                    ? _buildDailyEntries(
                                        context: context,
                                        l10n: l10n,
                                        result: result,
                                        selectedWeekday: selectedWeekday,
                                      )
                                    : _buildWeeklyEntries(
                                        context: context,
                                        l10n: l10n,
                                        result: result,
                                      ),
                              AsyncFailure<
                                CachedResourceResult<List<RoutineEntryDto>>
                              >(:final message) =>
                                SaicErrorState(
                                  message: message,
                                  retryLabel: l10n.retryButton,
                                  onRetry: _routineCubit.load,
                                ),
                              _ => const SaicLoadingView(),
                            },
                          ),
                        ),
                      ],
                    );
                  },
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
                      ) =>
                        data.assignments.isEmpty
                            ? SaicSurfaceCard(
                                child: Text(l10n.noClassesAssigned),
                              )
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
                      ) =>
                        SaicErrorState(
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
                      ) =>
                        overview.subjectOfferings.isEmpty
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
                      ) =>
                        SaicErrorState(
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

  Widget _buildCacheBanner(BuildContext context, AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
      child: SaicSurfaceCard(
        child: Row(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 16),
            const SizedBox(width: SaicSpacing.xs),
            Expanded(
              child: Text(
                l10n.offlineCachedBanner,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyEntries({
    required BuildContext context,
    required AppLocalizations l10n,
    required CachedResourceResult<List<RoutineEntryDto>> result,
    required String selectedWeekday,
  }) {
    final entries = result.data;
    final selectedDateIso = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final dayEntries = entries
        .where((e) => e.weekday == selectedWeekday)
        .toList();

    if (dayEntries.isEmpty) {
      return Column(
        children: [
          if (result.isFromCache) _buildCacheBanner(context, l10n),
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
        if (result.isFromCache) _buildCacheBanner(context, l10n),
        for (var i = 0; i < dayEntries.length; i++)
          _buildClassCardItem(
            context: context,
            l10n: l10n,
            entry: dayEntries[i],
            index: i,
            selectedDateIso: selectedDateIso,
          ),
      ],
    );
  }

  Widget _buildWeeklyEntries({
    required BuildContext context,
    required AppLocalizations l10n,
    required CachedResourceResult<List<RoutineEntryDto>> result,
  }) {
    final entries = result.data;
    if (entries.isEmpty) {
      return Column(
        children: [
          if (result.isFromCache) _buildCacheBanner(context, l10n),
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

    final grouped = <String, List<RoutineEntryDto>>{};
    for (final day in _orderedWeekdays) {
      final list = entries.where((e) => e.weekday == day).toList();
      if (list.isNotEmpty) grouped[day] = list;
    }

    final selectedDateIso = DateFormat('yyyy-MM-dd').format(_selectedDate);
    var runningIndex = 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.isFromCache) _buildCacheBanner(context, l10n),
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.only(
              top: SaicSpacing.xs,
              bottom: SaicSpacing.xs,
            ),
            child: Text(
              entry.key[0] + entry.key.substring(1).toLowerCase(),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          for (final item in entry.value)
            _buildClassCardItem(
              context: context,
              l10n: l10n,
              entry: item,
              index: runningIndex++,
              selectedDateIso: selectedDateIso,
            ),
        ],
      ],
    );
  }

  Widget _buildClassCardItem({
    required BuildContext context,
    required AppLocalizations l10n,
    required RoutineEntryDto entry,
    required int index,
    required String selectedDateIso,
  }) {
    RoutineExceptionDto? activeException;
    for (final ex in entry.exceptions) {
      if (ex.exceptionDate.startsWith(selectedDateIso)) {
        activeException = ex;
        break;
      }
    }
    final isCancelled = activeException?.type == 'CANCELLED';
    final isRescheduled = activeException?.type == 'RESCHEDULED';
    final startTime = isRescheduled && activeException?.overrideStartTime != null
        ? activeException!.overrideStartTime!
        : entry.startTime;
    final endTime = isRescheduled && activeException?.overrideEndTime != null
        ? activeException!.overrideEndTime!
        : entry.endTime;
    final displayTime =
        '${_formatDisplayTime(startTime)} – ${_formatDisplayTime(endTime)}';
    final displayRoom =
        isRescheduled &&
            activeException?.overrideRoom != null &&
            activeException!.overrideRoom!.isNotEmpty
        ? activeException.overrideRoom!
        : entry.room;
    final personOrSection = widget.isTeacher
        ? entry.sectionName
        : entry.teacherName;
    final exceptionNote =
        activeException != null &&
            activeException.reason != null &&
            activeException.reason!.isNotEmpty
        ? '${activeException.exceptionDate.length >= 10 ? activeException.exceptionDate.substring(0, 10) : activeException.exceptionDate}: ${activeException.reason}'
        : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
      child: SaicStaggeredEntrance(
        index: index,
        child: _ScheduleClassCard(
          dotColor: _dotColorForIndex(index),
          title: '${entry.subjectCode} – ${entry.subjectName}',
          timeLabel: displayTime,
          roomLabel: 'Room: $displayRoom',
          subtitleLabel: personOrSection,
          isCancelled: isCancelled,
          isRescheduled: isRescheduled,
          cancelledLabel: l10n.classCancelledLabel,
          rescheduledLabel: l10n.classRescheduledLabel,
          exceptionNote: exceptionNote,
        ),
      ),
    );
  }
}

class _MonthCalendarCard extends StatelessWidget {
  const _MonthCalendarCard({
    required this.visibleMonth,
    required this.selectedDate,
    required this.localeCode,
    required this.activeWeekdays,
    required this.selectDateTooltip,
    required this.onSelectDate,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onPickDate,
  });

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final String localeCode;
  final Set<String> activeWeekdays;
  final String selectDateTooltip;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onPickDate;

  static const _dayLabels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final monthTitle = DateFormat('MMMM yyyy', localeCode).format(visibleMonth);

    final firstOfMonth = DateTime(visibleMonth.year, visibleMonth.month, 1);
    final daysInMonth = DateTime(
      visibleMonth.year,
      visibleMonth.month + 1,
      0,
    ).day;
    final leadingEmpty = firstOfMonth.weekday % 7; // Sun=0..Sat=6
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: isDark ? SaicSurfaceColors.darkContent : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? scheme.outlineVariant : SaicPalette.iceBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.25)
                : SaicPalette.skyPrimary.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).previousPageTooltip,
                onPressed: onPreviousMonth,
                icon: const Icon(Icons.chevron_left_rounded),
                visualDensity: VisualDensity.compact,
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        monthTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? scheme.onSurface
                                  : SaicPalette.inkPrimary,
                            ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Tooltip(
                      message: selectDateTooltip,
                      child: IconButton(
                        onPressed: onPickDate,
                        icon: Icon(
                          Icons.calendar_month_outlined,
                          size: 18,
                          color: scheme.primary,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).nextPageTooltip,
                onPressed: onNextMonth,
                icon: const Icon(Icons.chevron_right_rounded),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: _dayLabels
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 6),
          for (var row = 0; row < totalCells ~/ 7; row++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final cellIndex = row * 7 + col;
                          final dayNum = cellIndex - leadingEmpty + 1;
                          if (dayNum < 1 || dayNum > daysInMonth) {
                            return const SizedBox(height: 36);
                          }
                          final cellDate = DateTime(
                            visibleMonth.year,
                            visibleMonth.month,
                            dayNum,
                          );
                          final isSelected = _isSameDay(cellDate, selectedDate);
                          final isToday = _isSameDay(cellDate, DateTime.now());
                          final hasClasses = activeWeekdays.contains(
                            _weekdayEnumFor(cellDate),
                          );

                          return InkWell(
                            onTap: () => onSelectDate(cellDate),
                            borderRadius: BorderRadius.circular(18),
                            child: SizedBox(
                              height: 36,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 28,
                                    height: 28,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isSelected
                                          ? const Color(0xFF1565F5)
                                          : (isToday
                                                ? SaicPalette.skySoft
                                                : Colors.transparent),
                                    ),
                                    child: Text(
                                      '$dayNum',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            fontWeight: isSelected || isToday
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? Colors.white
                                                : (isToday
                                                      ? SaicPalette.skyPrimary
                                                      : (isDark
                                                            ? scheme.onSurface
                                                            : SaicPalette
                                                                  .inkPrimary)),
                                          ),
                                    ),
                                  ),
                                  if (hasClasses && !isSelected)
                                    Container(
                                      width: 4,
                                      height: 4,
                                      margin: const EdgeInsets.only(top: 1),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: SaicPalette.skyPrimary
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ScheduleClassCard extends StatelessWidget {
  const _ScheduleClassCard({
    required this.dotColor,
    required this.title,
    required this.timeLabel,
    required this.roomLabel,
    required this.subtitleLabel,
    required this.isCancelled,
    required this.isRescheduled,
    required this.cancelledLabel,
    required this.rescheduledLabel,
    this.exceptionNote,
  });

  final Color dotColor;
  final String title;
  final String timeLabel;
  final String roomLabel;
  final String subtitleLabel;
  final bool isCancelled;
  final bool isRescheduled;
  final String cancelledLabel;
  final String rescheduledLabel;
  final String? exceptionNote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? SaicSurfaceColors.darkContent : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? scheme.outlineVariant : SaicPalette.iceBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.22)
                : SaicPalette.skyPrimary.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isCancelled ? scheme.error : dotColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isDark ? scheme.onSurface : SaicPalette.inkPrimary,
                    decoration: isCancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        timeLabel,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          roomLabel,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (subtitleLabel.trim().isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_outline_rounded,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            subtitleLabel,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (isCancelled || isRescheduled) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (isCancelled)
                        SaicStatusChip(
                          label: cancelledLabel,
                          tone: SaicTone.danger,
                        ),
                      if (isRescheduled)
                        SaicStatusChip(
                          label: rescheduledLabel,
                          tone: SaicTone.warning,
                        ),
                    ],
                  ),
                ],
                if (exceptionNote != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    exceptionNote!,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
