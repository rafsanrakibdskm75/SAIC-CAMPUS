import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../academic_modules/data/academic_modules_repository.dart';

class StudentResultsState extends Equatable {
  const StudentResultsState({
    this.campusResults = const AsyncInitial(),
    this.boardResult = const AsyncInitial(),
    this.curriculum = 'diploma_in_engineering',
    this.regulation = '2022',
    this.boardRoll = '',
  });

  final AsyncDataState<List<StudentExamResultDto>> campusResults;
  final AsyncDataState<Map<String, dynamic>?> boardResult;
  final String curriculum;
  final String regulation;
  final String boardRoll;

  StudentResultsState copyWith({
    AsyncDataState<List<StudentExamResultDto>>? campusResults,
    AsyncDataState<Map<String, dynamic>?>? boardResult,
    String? curriculum,
    String? regulation,
    String? boardRoll,
  }) {
    return StudentResultsState(
      campusResults: campusResults ?? this.campusResults,
      boardResult: boardResult ?? this.boardResult,
      curriculum: curriculum ?? this.curriculum,
      regulation: regulation ?? this.regulation,
      boardRoll: boardRoll ?? this.boardRoll,
    );
  }

  @override
  List<Object?> get props => [
    campusResults,
    boardResult,
    curriculum,
    regulation,
    boardRoll,
  ];
}

/// Manages campus semester results AND curriculum/regulation-selectable board
/// result lookup (supporting both Diploma and BSc curricula per SRS §4.7).
class StudentResultsCubit extends Cubit<StudentResultsState> {
  StudentResultsCubit({
    required this._modulesRepository,
    required this._dio,
    String initialRoll = '',
    String? departmentHint,
  }) : super(
         StudentResultsState(
           boardRoll: initialRoll.trim(),
           curriculum: _inferCurriculum(departmentHint),
         ),
       );

  final AcademicModulesRepository _modulesRepository;
  final Dio _dio;

  static String _inferCurriculum(String? hint) {
    final lower = (hint ?? '').toLowerCase();
    if (lower.contains('bsc') || lower.contains('b.sc')) {
      return 'bsc_in_engineering';
    }
    if (lower.contains('textile')) {
      return 'diploma_in_textile';
    }
    return 'diploma_in_engineering';
  }

  Future<void> loadAll() async {
    await Future.wait([loadCampusResults(), lookupBoardResult()]);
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

  Future<void> updateBoardOptions({
    String? curriculum,
    String? regulation,
    String? boardRoll,
  }) async {
    emit(
      state.copyWith(
        curriculum: curriculum ?? state.curriculum,
        regulation: regulation ?? state.regulation,
        boardRoll: boardRoll?.trim() ?? state.boardRoll,
      ),
    );
    await lookupBoardResult();
  }

  Future<void> lookupBoardResult() async {
    final roll = state.boardRoll;
    if (!RegExp(r'^\d{6,10}$').hasMatch(roll)) {
      if (!isClosed) {
        emit(state.copyWith(boardResult: const AsyncSuccess(null)));
      }
      return;
    }
    // BTEB board lookup only applies to Diploma curricula; BSc uses university
    // campus results above.
    if (state.curriculum == 'bsc_in_engineering') {
      if (!isClosed) {
        emit(state.copyWith(boardResult: const AsyncSuccess(null)));
      }
      return;
    }

    if (!isClosed) {
      emit(
        state.copyWith(
          boardResult: AsyncLoading(
            previousData: state.boardResult.valueOrNull,
          ),
        ),
      );
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/board-results/lookup',
        queryParameters: <String, dynamic>{
          'roll': roll,
          'curriculum': state.curriculum,
          'regulation': state.regulation,
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (!isClosed) {
        emit(state.copyWith(boardResult: AsyncSuccess(data)));
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            boardResult: AsyncFailure(
              SaicApiError.message(
                e,
                fallback: 'Could not fetch BTEB board result right now.',
              ),
              error: e,
            ),
          ),
        );
      }
    }
  }
}
