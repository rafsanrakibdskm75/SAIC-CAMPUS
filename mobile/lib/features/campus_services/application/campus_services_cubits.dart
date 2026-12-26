import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/network/api_error_helper.dart';
import '../data/campus_services_dtos.dart';
import '../data/campus_services_repository.dart';

class StudentFeesCubit extends AsyncDataCubit<StudentFeesResponseDto> {
  StudentFeesCubit({
    required CampusServicesRepository repository,
    required String userId,
  }) : super(
         () => repository.fetchStudentFees(userId: userId),
         isFromCacheResolver: (r) => r.isFromCache,
         fallbackErrorMessage: 'Unable to load fee ledger.',
       );
}

class StudentLibraryState extends Equatable {
  const StudentLibraryState({
    this.data = const AsyncInitial(),
    this.searchQuery = '',
  });

  final AsyncDataState<StudentLibraryResponseDto> data;
  final String searchQuery;

  StudentLibraryState copyWith({
    AsyncDataState<StudentLibraryResponseDto>? data,
    String? searchQuery,
  }) => StudentLibraryState(
    data: data ?? this.data,
    searchQuery: searchQuery ?? this.searchQuery,
  );

  @override
  List<Object?> get props => [data, searchQuery];
}

class StudentLibraryCubit extends Cubit<StudentLibraryState> {
  StudentLibraryCubit({
    required this._repository,
    required this._userId,
    bool autoLoad = true,
  }) : super(const StudentLibraryState()) {
    if (autoLoad) {
      load();
    }
  }

  final CampusServicesRepository _repository;
  final String _userId;

  Future<void> load({String? search, bool showLoading = true}) async {
    final query = search ?? state.searchQuery;
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          searchQuery: query,
          data: AsyncLoading(previousData: state.data.valueOrNull),
        ),
      );
    } else if (!isClosed) {
      emit(state.copyWith(searchQuery: query));
    }

    try {
      final result = await _repository.fetchStudentLibrary(
        userId: _userId,
        search: query,
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            searchQuery: query,
            data: AsyncSuccess(result, isFromCache: result.isFromCache),
          ),
        );
      }
    } catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            searchQuery: query,
            data: AsyncFailure(
              SaicApiError.message(
                error,
                fallback: 'Unable to load library records.',
              ),
              error: error,
              previousData: state.data.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  Future<void> refresh() => load(showLoading: false);
}

class StudentTransportCubit extends AsyncDataCubit<StudentTransportResponseDto> {
  StudentTransportCubit({
    required CampusServicesRepository repository,
    required String userId,
  }) : super(
         () => repository.fetchStudentTransport(userId: userId),
         isFromCacheResolver: (r) => r.isFromCache,
         fallbackErrorMessage: 'Unable to load transport schedule.',
       );
}

class StudentRequestsState extends Equatable {
  const StudentRequestsState({
    this.data = const AsyncInitial(),
    this.isSubmitting = false,
    this.cancellingId,
    this.actionError,
    this.actionSuccess,
  });

  final AsyncDataState<StudentRequestsResponseDto> data;
  final bool isSubmitting;
  final String? cancellingId;
  final String? actionError;
  final String? actionSuccess;

  StudentRequestsState copyWith({
    AsyncDataState<StudentRequestsResponseDto>? data,
    bool? isSubmitting,
    String? cancellingId,
    bool clearCancellingId = false,
    String? actionError,
    bool clearActionError = false,
    String? actionSuccess,
    bool clearActionSuccess = false,
  }) => StudentRequestsState(
    data: data ?? this.data,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    cancellingId: clearCancellingId ? null : (cancellingId ?? this.cancellingId),
    actionError: clearActionError ? null : (actionError ?? this.actionError),
    actionSuccess: clearActionSuccess
        ? null
        : (actionSuccess ?? this.actionSuccess),
  );

  @override
  List<Object?> get props => [
    data,
    isSubmitting,
    cancellingId,
    actionError,
    actionSuccess,
  ];
}

class StudentRequestsCubit extends Cubit<StudentRequestsState> {
  StudentRequestsCubit({
    required this._repository,
    required this._userId,
    bool autoLoad = true,
  }) : super(const StudentRequestsState()) {
    if (autoLoad) {
      load();
    }
  }

  final CampusServicesRepository _repository;
  final String _userId;

  Future<void> load({bool showLoading = true}) async {
    if (showLoading && !isClosed) {
      emit(
        state.copyWith(
          data: AsyncLoading(previousData: state.data.valueOrNull),
          clearActionError: true,
        ),
      );
    }
    try {
      final result = await _repository.fetchStudentRequests(userId: _userId);
      if (!isClosed) {
        emit(
          state.copyWith(
            data: AsyncSuccess(result, isFromCache: result.isFromCache),
          ),
        );
      }
    } catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            data: AsyncFailure(
              SaicApiError.message(
                error,
                fallback: 'Unable to load requests.',
              ),
              error: error,
              previousData: state.data.valueOrNull,
            ),
          ),
        );
      }
    }
  }

  Future<void> refresh() => load(showLoading: false);

  Future<bool> submitLeave({
    required String leaveType,
    required String fromDate,
    required String toDate,
    required String reason,
  }) async {
    if (isClosed) return false;
    emit(
      state.copyWith(
        isSubmitting: true,
        clearActionError: true,
        clearActionSuccess: true,
      ),
    );
    try {
      await _repository.submitLeaveRequest(
        leaveType: leaveType,
        fromDate: fromDate,
        toDate: toDate,
        reason: reason,
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            isSubmitting: false,
            actionSuccess: 'Leave request submitted.',
          ),
        );
      }
      await load(showLoading: false);
      return true;
    } catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            isSubmitting: false,
            actionError: SaicApiError.message(
              error,
              fallback: 'Unable to submit leave request.',
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<bool> cancelLeave(String leaveId) async {
    if (isClosed) return false;
    emit(
      state.copyWith(
        cancellingId: leaveId,
        clearActionError: true,
        clearActionSuccess: true,
      ),
    );
    try {
      await _repository.cancelLeaveRequest(leaveId);
      if (!isClosed) {
        emit(
          state.copyWith(
            clearCancellingId: true,
            actionSuccess: 'Leave request cancelled.',
          ),
        );
      }
      await load(showLoading: false);
      return true;
    } catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            clearCancellingId: true,
            actionError: SaicApiError.message(
              error,
              fallback: 'Unable to cancel leave request.',
            ),
          ),
        );
      }
      return false;
    }
  }
}
