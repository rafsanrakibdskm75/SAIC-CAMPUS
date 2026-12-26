import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../network/api_error_helper.dart';

/// Mutually exclusive async data state powered by Dart 3 sealed classes.
sealed class AsyncDataState<T> extends Equatable {
  const AsyncDataState();

  bool get isLoading => this is AsyncLoading<T>;
  bool get hasData => this is AsyncSuccess<T>;
  T? get valueOrNull => switch (this) {
    AsyncSuccess<T>(:final data) => data,
    AsyncLoading<T>(:final previousData) => previousData,
    AsyncFailure<T>(:final previousData) => previousData,
    AsyncInitial<T>() => null,
  };

  @override
  List<Object?> get props => const [];
}

final class AsyncInitial<T> extends AsyncDataState<T> {
  const AsyncInitial();
}

final class AsyncLoading<T> extends AsyncDataState<T> {
  const AsyncLoading({this.previousData});

  final T? previousData;

  @override
  List<Object?> get props => [previousData];
}

final class AsyncSuccess<T> extends AsyncDataState<T> {
  const AsyncSuccess(this.data, {this.isFromCache = false});

  final T data;
  final bool isFromCache;

  @override
  List<Object?> get props => [data, isFromCache];
}

final class AsyncFailure<T> extends AsyncDataState<T> {
  const AsyncFailure(
    this.message, {
    this.error,
    this.previousData,
  });

  final String message;
  final Object? error;
  final T? previousData;

  @override
  List<Object?> get props => [message, previousData];
}

/// Reusable Cubit for single-resource fetch/refresh flows with automatic
/// friendly error mapping via [SaicApiError].
class AsyncDataCubit<T> extends Cubit<AsyncDataState<T>> {
  AsyncDataCubit(
    this._loader, {
    this.fallbackErrorMessage = 'Unable to load data. Please try again.',
    this._isFromCacheResolver,
    bool autoLoad = true,
  }) : super(const AsyncInitial()) {
    if (autoLoad) {
      load();
    }
  }

  final Future<T> Function() _loader;
  final String fallbackErrorMessage;
  final bool Function(T data)? _isFromCacheResolver;

  Future<void> load({bool showLoading = true}) async {
    final prev = state.valueOrNull;
    if (showLoading && !isClosed) {
      emit(AsyncLoading<T>(previousData: prev));
    }
    try {
      final data = await _loader();
      if (isClosed) return;
      emit(
        AsyncSuccess<T>(
          data,
          isFromCache: _isFromCacheResolver?.call(data) ?? false,
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(
        AsyncFailure<T>(
          SaicApiError.message(error, fallback: fallbackErrorMessage),
          error: error,
          previousData: prev,
        ),
      );
    }
  }

  Future<void> refresh() => load(showLoading: state is! AsyncSuccess<T>);

  void setData(T data, {bool isFromCache = false}) {
    if (!isClosed) {
      emit(AsyncSuccess<T>(data, isFromCache: isFromCache));
    }
  }
}
