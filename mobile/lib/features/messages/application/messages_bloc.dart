import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_error_helper.dart';
import '../data/messages_repository.dart';

class MessagesState extends Equatable {
  const MessagesState({
    this.contacts = const <MessageContactDto>[],
    this.loadingContacts = true,
    this.contactsError,
    this.searchQuery = '',
    this.selectedPeer,
    this.messages = const <CampusMessageDto>[],
    this.loadingThread = false,
    this.threadError,
    this.sending = false,
    this.sendError,
  });

  final List<MessageContactDto> contacts;
  final bool loadingContacts;
  final String? contactsError;
  final String searchQuery;
  final MessageContactDto? selectedPeer;
  final List<CampusMessageDto> messages;
  final bool loadingThread;
  final String? threadError;
  final bool sending;
  final String? sendError;

  MessagesState copyWith({
    List<MessageContactDto>? contacts,
    bool? loadingContacts,
    String? contactsError,
    bool clearContactsError = false,
    String? searchQuery,
    MessageContactDto? selectedPeer,
    bool clearPeer = false,
    List<CampusMessageDto>? messages,
    bool? loadingThread,
    String? threadError,
    bool clearThreadError = false,
    bool? sending,
    String? sendError,
    bool clearSendError = false,
  }) {
    return MessagesState(
      contacts: contacts ?? this.contacts,
      loadingContacts: loadingContacts ?? this.loadingContacts,
      contactsError: clearContactsError ? null : (contactsError ?? this.contactsError),
      searchQuery: searchQuery ?? this.searchQuery,
      selectedPeer: clearPeer ? null : (selectedPeer ?? this.selectedPeer),
      messages: messages ?? this.messages,
      loadingThread: loadingThread ?? this.loadingThread,
      threadError: clearThreadError ? null : (threadError ?? this.threadError),
      sending: sending ?? this.sending,
      sendError: clearSendError ? null : (sendError ?? this.sendError),
    );
  }

  @override
  List<Object?> get props => [
    contacts.length,
    loadingContacts,
    contactsError,
    searchQuery,
    selectedPeer?.userId,
    messages.length,
    messages.isEmpty ? null : messages.last.id,
    loadingThread,
    threadError,
    sending,
    sendError,
  ];
}

sealed class MessagesEvent extends Equatable {
  const MessagesEvent();

  @override
  List<Object?> get props => const [];
}

final class MessagesContactsRequested extends MessagesEvent {
  const MessagesContactsRequested({this.query = ''});

  final String query;

  @override
  List<Object?> get props => [query];
}

final class MessagesThreadOpened extends MessagesEvent {
  const MessagesThreadOpened(this.peer);

  final MessageContactDto peer;

  @override
  List<Object?> get props => [peer.userId];
}

final class MessagesThreadRefreshed extends MessagesEvent {
  const MessagesThreadRefreshed();
}

final class MessagesThreadClosed extends MessagesEvent {
  const MessagesThreadClosed();
}

final class MessagesSent extends MessagesEvent {
  const MessagesSent(this.body);

  final String body;

  @override
  List<Object?> get props => [body];
}

class MessagesBloc extends Bloc<MessagesEvent, MessagesState> {
  MessagesBloc(this._repository) : super(const MessagesState()) {
    on<MessagesContactsRequested>(_onLoadContacts, transformer: restartable());
    on<MessagesThreadOpened>(_onOpenThread, transformer: restartable());
    on<MessagesThreadRefreshed>(_onRefreshThread, transformer: droppable());
    on<MessagesThreadClosed>(_onCloseThread);
    on<MessagesSent>(_onSend, transformer: droppable());
  }

  final MessagesRepository _repository;

  Future<void> _onLoadContacts(
    MessagesContactsRequested event,
    Emitter<MessagesState> emit,
  ) async {
    emit(
      state.copyWith(
        loadingContacts: true,
        searchQuery: event.query,
        clearContactsError: true,
      ),
    );
    try {
      final list = await _repository.fetchContacts(query: event.query);
      emit(state.copyWith(contacts: list, loadingContacts: false));
    } catch (error) {
      emit(
        state.copyWith(
          loadingContacts: false,
          contactsError: SaicApiError.message(
            error,
            fallback: 'Could not load contacts.',
          ),
        ),
      );
    }
  }

  Future<void> _onOpenThread(
    MessagesThreadOpened event,
    Emitter<MessagesState> emit,
  ) async {
    emit(
      state.copyWith(
        selectedPeer: event.peer,
        loadingThread: true,
        messages: const <CampusMessageDto>[],
        clearThreadError: true,
        clearSendError: true,
      ),
    );
    try {
      final msgs = await _repository.fetchThread(event.peer.userId);
      final updatedContacts = [
        for (final c in state.contacts)
          if (c.userId == event.peer.userId)
            MessageContactDto(
              userId: c.userId,
              fullName: c.fullName,
              email: c.email,
              role: c.role,
              uniqueId: c.uniqueId,
              subtitle: c.subtitle,
              unreadCount: 0,
            )
          else
            c,
      ];
      emit(
        state.copyWith(
          messages: msgs,
          contacts: updatedContacts,
          loadingThread: false,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          loadingThread: false,
          threadError: SaicApiError.message(
            error,
            fallback: 'Could not load conversation.',
          ),
        ),
      );
    }
  }

  Future<void> _onRefreshThread(
    MessagesThreadRefreshed event,
    Emitter<MessagesState> emit,
  ) async {
    final peer = state.selectedPeer;
    if (peer == null) return;
    try {
      final msgs = await _repository.fetchThread(peer.userId);
      emit(state.copyWith(messages: msgs, clearThreadError: true));
    } catch (_) {}
  }

  void _onCloseThread(
    MessagesThreadClosed event,
    Emitter<MessagesState> emit,
  ) {
    emit(
      state.copyWith(
        clearPeer: true,
        messages: const <CampusMessageDto>[],
        clearThreadError: true,
        clearSendError: true,
      ),
    );
  }

  Future<void> _onSend(
    MessagesSent event,
    Emitter<MessagesState> emit,
  ) async {
    final peer = state.selectedPeer;
    final trimmed = event.body.trim();
    if (peer == null || trimmed.isEmpty) return;
    emit(state.copyWith(sending: true, clearSendError: true));
    try {
      final sent = await _repository.sendMessage(
        recipientUserId: peer.userId,
        body: trimmed,
      );
      emit(
        state.copyWith(
          sending: false,
          messages: [...state.messages, sent],
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          sending: false,
          sendError: SaicApiError.message(
            error,
            fallback: 'Could not send message.',
          ),
        ),
      );
    }
  }
}
