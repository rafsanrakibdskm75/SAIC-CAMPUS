import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/notification_dtos.dart';
import '../data/notifications_repository.dart';

class NotificationsState extends Equatable {
  const NotificationsState({
    this.unreadCount = 0,
    this.items = const <AppNotificationDto>[],
    this.total = 0,
    this.isFromCache = false,
    this.loadingList = false,
    this.listError,
    this.preferences = const <NotificationPreferenceDto>[],
    this.loadingPreferences = false,
    this.preferencesError,
    this.savingPreferenceKey,
  });

  final int unreadCount;
  final List<AppNotificationDto> items;
  final int total;
  final bool isFromCache;
  final bool loadingList;
  final String? listError;
  final List<NotificationPreferenceDto> preferences;
  final bool loadingPreferences;
  final String? preferencesError;
  final String? savingPreferenceKey;

  NotificationsState copyWith({
    int? unreadCount,
    List<AppNotificationDto>? items,
    int? total,
    bool? isFromCache,
    bool? loadingList,
    String? listError,
    bool clearListError = false,
    List<NotificationPreferenceDto>? preferences,
    bool? loadingPreferences,
    String? preferencesError,
    bool clearPreferencesError = false,
    String? savingPreferenceKey,
    bool clearSavingKey = false,
  }) {
    return NotificationsState(
      unreadCount: unreadCount ?? this.unreadCount,
      items: items ?? this.items,
      total: total ?? this.total,
      isFromCache: isFromCache ?? this.isFromCache,
      loadingList: loadingList ?? this.loadingList,
      listError: clearListError ? null : (listError ?? this.listError),
      preferences: preferences ?? this.preferences,
      loadingPreferences: loadingPreferences ?? this.loadingPreferences,
      preferencesError: clearPreferencesError
          ? null
          : (preferencesError ?? this.preferencesError),
      savingPreferenceKey: clearSavingKey
          ? null
          : (savingPreferenceKey ?? this.savingPreferenceKey),
    );
  }

  @override
  List<Object?> get props => [
    unreadCount,
    items.length,
    total,
    isFromCache,
    loadingList,
    listError,
    preferences.length,
    loadingPreferences,
    preferencesError,
    savingPreferenceKey,
  ];
}

sealed class NotificationsEvent extends Equatable {
  const NotificationsEvent();

  @override
  List<Object?> get props => const [];
}

final class NotificationsUnreadRequested extends NotificationsEvent {
  const NotificationsUnreadRequested();
}

final class NotificationsListRequested extends NotificationsEvent {
  const NotificationsListRequested({required this.userId});

  final String userId;

  @override
  List<Object?> get props => [userId];
}

final class NotificationMarkedRead extends NotificationsEvent {
  const NotificationMarkedRead({required this.id, required this.userId});

  final String id;
  final String userId;

  @override
  List<Object?> get props => [id, userId];
}

final class NotificationsAllMarkedRead extends NotificationsEvent {
  const NotificationsAllMarkedRead({required this.userId});

  final String userId;

  @override
  List<Object?> get props => [userId];
}

final class NotificationPreferencesRequested extends NotificationsEvent {
  const NotificationPreferencesRequested();
}

final class NotificationPreferenceToggled extends NotificationsEvent {
  const NotificationPreferenceToggled({
    required this.category,
    required this.inAppEnabled,
    required this.pushEnabled,
    required this.emailEnabled,
  });

  final String category;
  final bool inAppEnabled;
  final bool pushEnabled;
  final bool emailEnabled;

  @override
  List<Object?> get props => [category, inAppEnabled, pushEnabled, emailEnabled];
}

final class NotificationsReset extends NotificationsEvent {
  const NotificationsReset();
}

class NotificationsBloc extends Bloc<NotificationsEvent, NotificationsState> {
  NotificationsBloc(this._repository) : super(const NotificationsState()) {
    on<NotificationsUnreadRequested>(_onUnread, transformer: droppable());
    on<NotificationsListRequested>(_onLoadList, transformer: restartable());
    on<NotificationMarkedRead>(_onMarkRead);
    on<NotificationsAllMarkedRead>(_onMarkAllRead, transformer: droppable());
    on<NotificationPreferencesRequested>(_onLoadPreferences, transformer: droppable());
    on<NotificationPreferenceToggled>(_onTogglePreference);
    on<NotificationsReset>((_, emit) => emit(const NotificationsState()));
  }

  final NotificationsRepository _repository;

  Future<void> _onUnread(
    NotificationsUnreadRequested event,
    Emitter<NotificationsState> emit,
  ) async {
    try {
      final count = await _repository.fetchUnreadCount();
      emit(state.copyWith(unreadCount: count));
    } catch (_) {
      // Non-fatal badge fetch.
    }
  }

  Future<void> _onLoadList(
    NotificationsListRequested event,
    Emitter<NotificationsState> emit,
  ) async {
    if (event.userId.isEmpty) {
      emit(const NotificationsState());
      return;
    }
    emit(state.copyWith(loadingList: true, clearListError: true));
    try {
      final res = await _repository.fetchNotifications(userId: event.userId);
      emit(
        state.copyWith(
          loadingList: false,
          items: res.items,
          unreadCount: res.unreadCount,
          total: res.total,
          isFromCache: res.isFromCache,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          loadingList: false,
          listError: SaicApiError.message(
            error,
            fallback: 'Could not load notifications.',
          ),
        ),
      );
    }
  }

  Future<void> _onMarkRead(
    NotificationMarkedRead event,
    Emitter<NotificationsState> emit,
  ) async {
    try {
      await _repository.markRead(event.id);
      add(NotificationsListRequested(userId: event.userId));
    } catch (_) {}
  }

  Future<void> _onMarkAllRead(
    NotificationsAllMarkedRead event,
    Emitter<NotificationsState> emit,
  ) async {
    try {
      await _repository.markAllRead();
      emit(state.copyWith(unreadCount: 0));
      add(NotificationsListRequested(userId: event.userId));
    } catch (_) {}
  }

  Future<void> _onLoadPreferences(
    NotificationPreferencesRequested event,
    Emitter<NotificationsState> emit,
  ) async {
    emit(state.copyWith(loadingPreferences: true, clearPreferencesError: true));
    try {
      final prefs = await _repository.fetchPreferences();
      emit(state.copyWith(loadingPreferences: false, preferences: prefs));
    } catch (error) {
      emit(
        state.copyWith(
          loadingPreferences: false,
          preferencesError: SaicApiError.message(
            error,
            fallback: 'Could not load notification preferences.',
          ),
        ),
      );
    }
  }

  Future<void> _onTogglePreference(
    NotificationPreferenceToggled event,
    Emitter<NotificationsState> emit,
  ) async {
    emit(state.copyWith(savingPreferenceKey: event.category));
    try {
      final updatedList = [
        for (final p in state.preferences)
          if (p.category == event.category)
            p.copyWith(
              inAppEnabled: event.inAppEnabled,
              pushEnabled: event.pushEnabled,
              emailEnabled: event.emailEnabled,
            )
          else
            p,
      ];
      final saved = await _repository.updatePreferences(updatedList);
      emit(state.copyWith(preferences: saved, clearSavingKey: true));
    } catch (error) {
      emit(
        state.copyWith(
          clearSavingKey: true,
          preferencesError: SaicApiError.message(
            error,
            fallback: 'Could not update preference.',
          ),
        ),
      );
    }
  }
}
