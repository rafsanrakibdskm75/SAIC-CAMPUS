import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/data/auth_repository.dart';

class StudentHomeState extends Equatable {
  const StudentHomeState({
    this.overview = const AsyncInitial(),
    this.routine = const AsyncInitial(),
    this.attendance = const AsyncInitial(),
    this.notices = const AsyncInitial(),
    this.assignments = const AsyncInitial(),
    this.results = const AsyncInitial(),
  });

  final AsyncDataState<StudentAcademicOverviewDto> overview;
  final AsyncDataState<CachedResourceResult<List<RoutineEntryDto>>> routine;
  final AsyncDataState<CachedResourceResult<StudentAttendanceSummaryDto>>
      attendance;
  final AsyncDataState<CachedResourceResult<List<NoticeDto>>> notices;
  final AsyncDataState<List<StudentAssignmentDto>> assignments;
  final AsyncDataState<List<StudentExamResultDto>> results;

  bool get anyFromCache =>
      (routine.valueOrNull?.isFromCache ?? false) ||
      (attendance.valueOrNull?.isFromCache ?? false) ||
      (notices.valueOrNull?.isFromCache ?? false);

  StudentHomeState copyWith({
    AsyncDataState<StudentAcademicOverviewDto>? overview,
    AsyncDataState<CachedResourceResult<List<RoutineEntryDto>>>? routine,
    AsyncDataState<CachedResourceResult<StudentAttendanceSummaryDto>>?
        attendance,
    AsyncDataState<CachedResourceResult<List<NoticeDto>>>? notices,
    AsyncDataState<List<StudentAssignmentDto>>? assignments,
    AsyncDataState<List<StudentExamResultDto>>? results,
  }) {
    return StudentHomeState(
      overview: overview ?? this.overview,
      routine: routine ?? this.routine,
      attendance: attendance ?? this.attendance,
      notices: notices ?? this.notices,
      assignments: assignments ?? this.assignments,
      results: results ?? this.results,
    );
  }

  @override
  List<Object?> get props => [
    overview,
    routine,
    attendance,
    notices,
    assignments,
    results,
  ];
}

/// Manages all independent sections of the Student Home dashboard so each
/// widget rebuilds via [BlocSelector] without re-rendering the entire tree.
class StudentHomeCubit extends Cubit<StudentHomeState> {
  StudentHomeCubit({
    required this._authRepository,
    required this._modulesRepository,
    required this._userId,
  }) : super(const StudentHomeState());

  final AuthRepository _authRepository;
  final AcademicModulesRepository _modulesRepository;
  final String _userId;

  Future<void> loadAll({bool showLoading = true}) async {
    await Future.wait([
      loadOverview(showLoading: showLoading),
      loadRoutine(showLoading: showLoading),
      loadAttendance(showLoading: showLoading),
      loadNotices(showLoading: showLoading),
      loadAssignments(showLoading: showLoading),
      loadResults(showLoading: showLoading),
    ]);
  }

  Future<void> refresh() => loadAll(showLoading: false);

  Future<void> loadOverview({bool showLoading = true}) async {
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          overview: AsyncLoading(previousData: state.overview.valueOrNull),
        ),
      );
    }
    try {
      final data = await _authRepository.fetchStudentAcademicOverview();
      if (!isClosed) emit(state.copyWith(overview: AsyncSuccess(data)));
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            overview: AsyncFailure(
              SaicApiError.message(e, fallback: 'Could not load academic info.'),
              error: e,
              previousData: state.overview.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  Future<void> loadRoutine({bool showLoading = true}) async {
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          routine: AsyncLoading(previousData: state.routine.valueOrNull),
        ),
      );
    }
    try {
      final data = await _modulesRepository.fetchStudentRoutineCached(_userId);
      if (!isClosed) {
        emit(
          state.copyWith(
            routine: AsyncSuccess(data, isFromCache: data.isFromCache),
          ),
        );
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            routine: AsyncFailure(
              SaicApiError.message(e, fallback: 'Could not load routine.'),
              error: e,
              previousData: state.routine.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  Future<void> loadAttendance({bool showLoading = true}) async {
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          attendance: AsyncLoading(previousData: state.attendance.valueOrNull),
        ),
      );
    }
    try {
      final data = await _modulesRepository.fetchStudentAttendanceCached(
        _userId,
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            attendance: AsyncSuccess(data, isFromCache: data.isFromCache),
          ),
        );
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            attendance: AsyncFailure(
              SaicApiError.message(e, fallback: 'Could not load attendance.'),
              error: e,
              previousData: state.attendance.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  Future<void> loadNotices({bool showLoading = true}) async {
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          notices: AsyncLoading(previousData: state.notices.valueOrNull),
        ),
      );
    }
    try {
      final data = await _modulesRepository.fetchStudentNoticesCached(_userId);
      if (!isClosed) {
        emit(
          state.copyWith(
            notices: AsyncSuccess(data, isFromCache: data.isFromCache),
          ),
        );
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            notices: AsyncFailure(
              SaicApiError.message(e, fallback: 'Could not load notices.'),
              error: e,
              previousData: state.notices.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  Future<void> loadAssignments({bool showLoading = true}) async {
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          assignments: AsyncLoading(
            previousData: state.assignments.valueOrNull,
          ),
        ),
      );
    }
    try {
      final data = await _modulesRepository.fetchStudentAssignments();
      if (!isClosed) emit(state.copyWith(assignments: AsyncSuccess(data)));
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            assignments: AsyncFailure(
              SaicApiError.message(e, fallback: 'Could not load assignments.'),
              error: e,
              previousData: state.assignments.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  Future<void> loadResults({bool showLoading = true}) async {
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          results: AsyncLoading(previousData: state.results.valueOrNull),
        ),
      );
    }
    try {
      final data = await _modulesRepository.fetchStudentResults();
      if (!isClosed) emit(state.copyWith(results: AsyncSuccess(data)));
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            results: AsyncFailure(
              SaicApiError.message(e, fallback: 'Could not load results.'),
              error: e,
              previousData: state.results.valueOrNull,
            ),
          ),
        );
      }
    }
  }
}
