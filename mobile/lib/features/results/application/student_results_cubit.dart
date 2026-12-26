import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../data/board_results_repository.dart';
import '../domain/board_result_models.dart';

enum BoardFeedbackKind {
  retrievedNew,
  updated,
  noChanges,
  unavailable,
}

class BoardRefreshFeedback extends Equatable {
  const BoardRefreshFeedback({
    required this.kind,
    required this.message,
  });

  final BoardFeedbackKind kind;
  final String message;

  @override
  List<Object?> get props => [kind, message];
}

class StudentResultsState extends Equatable {
  const StudentResultsState({
    this.campusResults = const AsyncInitial(),
    this.boardResult = const AsyncInitial(),
    this.curriculums = BoardCurriculumCatalog.fallbackCurriculums,
    this.curriculumsLoading = false,
    this.isRefreshingBoard = false,
    this.boardFeedback,
    this.curriculum = 'diploma_in_engineering',
    this.regulation = '2022',
    this.boardRoll = '',
  });

  final AsyncDataState<List<StudentExamResultDto>> campusResults;
  final AsyncDataState<BoardResultDto?> boardResult;
  final List<BoardCurriculumDto> curriculums;
  final bool curriculumsLoading;
  final bool isRefreshingBoard;
  final BoardRefreshFeedback? boardFeedback;
  final String curriculum;
  final String regulation;
  final String boardRoll;

  bool get hasValidRoll => RegExp(r'^\d{6,10}$').hasMatch(boardRoll.trim());

  StudentResultsState copyWith({
    AsyncDataState<List<StudentExamResultDto>>? campusResults,
    AsyncDataState<BoardResultDto?>? boardResult,
    List<BoardCurriculumDto>? curriculums,
    bool? curriculumsLoading,
    bool? isRefreshingBoard,
    BoardRefreshFeedback? boardFeedback,
    bool clearBoardFeedback = false,
    String? curriculum,
    String? regulation,
    String? boardRoll,
  }) {
    return StudentResultsState(
      campusResults: campusResults ?? this.campusResults,
      boardResult: boardResult ?? this.boardResult,
      curriculums: curriculums ?? this.curriculums,
      curriculumsLoading: curriculumsLoading ?? this.curriculumsLoading,
      isRefreshingBoard: isRefreshingBoard ?? this.isRefreshingBoard,
      boardFeedback: clearBoardFeedback
          ? null
          : (boardFeedback ?? this.boardFeedback),
      curriculum: curriculum ?? this.curriculum,
      regulation: regulation ?? this.regulation,
      boardRoll: boardRoll ?? this.boardRoll,
    );
  }

  @override
  List<Object?> get props => [
    campusResults,
    boardResult,
    curriculums,
    curriculumsLoading,
    isRefreshingBoard,
    boardFeedback,
    curriculum,
    regulation,
    boardRoll,
  ];
}

/// Manages College Exam results AND DB-cached BTEB Board Exam results.
///
/// Strict caching rules:
/// - Opening the screen, switching tabs, switching curriculum/regulation, and
///   pull-to-refresh ONLY perform normal DB-backed lookups (never `refresh=1`).
/// - ONLY [checkForBoardUpdate] sends `refresh=1` to contact BTEB upstream.
class StudentResultsCubit extends Cubit<StudentResultsState> {
  StudentResultsCubit({
    required this._modulesRepository,
    required Dio dio,
    BoardResultsRepository? boardRepository,
    String initialRoll = '',
    String? departmentHint,
  }) : _boardRepository = boardRepository ?? DioBoardResultsRepository(dio),
       super(
         StudentResultsState(
           boardRoll: _extractInitialRoll(initialRoll),
           curriculum: BoardCurriculumCatalog.inferFromDepartment(
             departmentHint,
           ),
         ),
       );

  final AcademicModulesRepository _modulesRepository;
  final BoardResultsRepository _boardRepository;

  static String _extractInitialRoll(String raw) {
    final trimmed = raw.trim();
    return RegExp(r'^\d{6,10}$').hasMatch(trimmed) ? trimmed : '';
  }

  /// Initial load when opening the Results screen.
  /// Loads campus results, dynamic BTEB curriculum list, and — if a valid
  /// profile roll is present — performs a normal DB-backed lookup only.
  Future<void> loadAll() async {
    await Future.wait([
      loadCampusResults(),
      loadCurriculums(),
      if (state.hasValidRoll) lookupBoardResult(),
    ]);
  }

  Future<void> loadCurriculums() async {
    if (!isClosed) {
      emit(state.copyWith(curriculumsLoading: true));
    }
    try {
      final list = await _boardRepository.fetchCurriculums();
      if (!isClosed) {
        final hasCurrent = list.any((c) => c.id == state.curriculum);
        emit(
          state.copyWith(
            curriculums: list,
            curriculumsLoading: false,
            curriculum: hasCurrent
                ? state.curriculum
                : (list.isNotEmpty ? list.first.id : state.curriculum),
          ),
        );
      }
    } catch (_) {
      if (!isClosed) {
        emit(state.copyWith(curriculumsLoading: false));
      }
    }
  }

  Future<void> loadCampusResults() async {
    if (!isClosed) {
      emit(
        state.copyWith(
          campusResults: AsyncLoading(
            previousData: state.campusResults.valueOrNull,
          ),
        ),
      );
    }
    try {
      final data = await _modulesRepository.fetchStudentResults();
      if (!isClosed) {
        emit(state.copyWith(campusResults: AsyncSuccess(data)));
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            campusResults: AsyncFailure(
              SaicApiError.message(e, fallback: 'Could not load results.'),
              error: e,
              previousData: state.campusResults.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  /// Updates curriculum, regulation, or roll and performs a normal DB-backed
  /// lookup (never contacts BTEB for an existing cached record).
  Future<void> updateBoardOptions({
    String? curriculum,
    String? regulation,
    String? boardRoll,
  }) async {
    final nextCurriculum = curriculum != null
        ? BoardCurriculumCatalog.normalize(curriculum)
        : state.curriculum;
    final nextRegulation = regulation?.trim() ?? state.regulation;
    final nextRoll = boardRoll?.trim() ?? state.boardRoll;

    if (!isClosed) {
      emit(
        state.copyWith(
          curriculum: nextCurriculum,
          regulation: nextRegulation,
          boardRoll: nextRoll,
          clearBoardFeedback: true,
        ),
      );
    }
    if (RegExp(r'^\d{6,10}$').hasMatch(nextRoll)) {
      await lookupBoardResult();
    } else if (!isClosed) {
      emit(state.copyWith(boardResult: const AsyncSuccess(null)));
    }
  }

  /// Normal DB-backed lookup. Used for initial load, manual search, option
  /// changes, and pull-to-refresh. Never triggers upstream refresh for cached
  /// records.
  Future<void> lookupBoardResult({bool showNewFeedback = false}) async {
    final roll = state.boardRoll.trim();
    if (!RegExp(r'^\d{6,10}$').hasMatch(roll)) {
      if (!isClosed) {
        emit(
          state.copyWith(
            boardResult: const AsyncSuccess(null),
            clearBoardFeedback: true,
          ),
        );
      }
      return;
    }

    if (!isClosed) {
      emit(
        state.copyWith(
          boardResult: AsyncLoading(
            previousData: state.boardResult.valueOrNull,
          ),
          clearBoardFeedback: true,
        ),
      );
    }
    try {
      final result = await _boardRepository.lookupBoardResult(
        roll: roll,
        curriculum: state.curriculum,
        regulation: state.regulation,
      );
      if (!isClosed) {
        final feedback = showNewFeedback && !result.cached
            ? const BoardRefreshFeedback(
                kind: BoardFeedbackKind.retrievedNew,
                message: 'New board result retrieved and saved on server.',
              )
            : null;
        emit(
          state.copyWith(
            boardResult: AsyncSuccess(result),
            boardFeedback: feedback,
            clearBoardFeedback: feedback == null,
          ),
        );
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            boardResult: AsyncFailure(
              SaicApiError.message(
                e,
                fallback: 'Could not load BTEB board result right now.',
              ),
              error: e,
              previousData: state.boardResult.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  /// Pull-to-refresh on the Board Exam tab: reloads server-saved data only,
  /// never triggers an upstream BTEB refresh.
  Future<void> reloadCachedBoardResult() async {
    if (!state.hasValidRoll) return;
    await lookupBoardResult();
  }

  /// Explicit user-initiated "Check for Update" action.
  /// Retains previously displayed result during loading and on failure.
  Future<void> checkForBoardUpdate() async {
    final roll = state.boardRoll.trim();
    if (!RegExp(r'^\d{6,10}$').hasMatch(roll) || state.isRefreshingBoard) {
      return;
    }

    final previous = state.boardResult.valueOrNull;
    if (!isClosed) {
      emit(
        state.copyWith(
          isRefreshingBoard: true,
          clearBoardFeedback: true,
        ),
      );
    }

    try {
      final refreshed = await _boardRepository.refreshBoardResult(
        roll: roll,
        curriculum: state.curriculum,
        regulation: state.regulation,
      );
      if (isClosed) return;

      final BoardRefreshFeedback feedback;
      if (refreshed.stale || refreshed.refreshError != null) {
        feedback = BoardRefreshFeedback(
          kind: BoardFeedbackKind.unavailable,
          message:
              refreshed.refreshError ??
              'BTEB is temporarily unavailable. Showing previously saved result.',
        );
      } else if (refreshed.updated) {
        feedback = BoardRefreshFeedback(
          kind: previous == null
              ? BoardFeedbackKind.retrievedNew
              : BoardFeedbackKind.updated,
          message: previous == null
              ? 'New board result retrieved and saved on server.'
              : 'Board result changed and updated on server.',
        );
      } else {
        feedback = const BoardRefreshFeedback(
          kind: BoardFeedbackKind.noChanges,
          message: 'No changes found. Your saved board result is up to date.',
        );
      }

      emit(
        state.copyWith(
          boardResult: AsyncSuccess(refreshed),
          isRefreshingBoard: false,
          boardFeedback: feedback,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      final errMsg = SaicApiError.message(
        e,
        fallback:
            'BTEB is temporarily unavailable. Showing previously saved result.',
      );
      if (previous != null) {
        // Retain and display the previously saved result on refresh failure.
        emit(
          state.copyWith(
            boardResult: AsyncSuccess(previous),
            isRefreshingBoard: false,
            boardFeedback: BoardRefreshFeedback(
              kind: BoardFeedbackKind.unavailable,
              message: errMsg,
            ),
          ),
        );
      } else {
        emit(
          state.copyWith(
            boardResult: AsyncFailure(errMsg, error: e),
            isRefreshingBoard: false,
            boardFeedback: BoardRefreshFeedback(
              kind: BoardFeedbackKind.unavailable,
              message: errMsg,
            ),
          ),
        );
      }
    }
  }
}
