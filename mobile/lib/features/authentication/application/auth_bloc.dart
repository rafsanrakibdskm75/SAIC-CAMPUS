import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/database/app_database.dart';
import '../../../core/demo/saic_demo_session.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/network/network_client.dart';
import '../../../core/storage/secure_token_storage.dart';
import '../../notifications/application/push_notification_service.dart';
import '../data/auth_repository.dart';

enum AuthSessionStatus { initializing, unauthenticated, authenticated }

final class AuthState extends Equatable {
  const AuthState({
    required this.status,
    this.user,
    this.verificationStatus,
    this.isBusy = false,
    this.errorMessage,
    this.errorCode,
  });

  const AuthState.initializing() : this(status: AuthSessionStatus.initializing);

  const AuthState.unauthenticated({
    String? errorMessage,
    String? errorCode,
    bool isBusy = false,
  }) : this(
         status: AuthSessionStatus.unauthenticated,
         errorMessage: errorMessage,
         errorCode: errorCode,
         isBusy: isBusy,
       );

  const AuthState.authenticated({
    required UserSummaryDto user,
    VerificationStatusDto? verificationStatus,
    bool isBusy = false,
    String? errorMessage,
  }) : this(
         status: AuthSessionStatus.authenticated,
         user: user,
         verificationStatus: verificationStatus,
         isBusy: isBusy,
         errorMessage: errorMessage,
       );

  final AuthSessionStatus status;
  final UserSummaryDto? user;
  final VerificationStatusDto? verificationStatus;
  final bool isBusy;
  final String? errorMessage;
  final String? errorCode;

  AuthState copyWith({
    AuthSessionStatus? status,
    UserSummaryDto? user,
    VerificationStatusDto? verificationStatus,
    bool? isBusy,
    String? errorMessage,
    String? errorCode,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: errorMessage,
      errorCode: errorCode,
    );
  }

  @override
  List<Object?> get props => [
    status,
    user?.id,
    user?.accountStatus,
    user?.fullName,
    user?.avatarUrl,
    user?.studentIdNumber,
    user?.bloodGroup,
    user?.idCardLocked,
    verificationStatus?.latestStatus,
    verificationStatus?.rejectionReason,
    verificationStatus?.attemptNumber,
    isBusy,
    errorMessage,
    errorCode,
  ];
}

sealed class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => const [];
}

final class AuthRestoreRequested extends AuthEvent {
  const AuthRestoreRequested();
}

final class AuthLoginRequested extends AuthEvent {
  const AuthLoginRequested({
    required this.email,
    required this.password,
    this.totpCode,
    this.completer,
  });

  final String email;
  final String password;
  final String? totpCode;
  final Completer<bool>? completer;

  @override
  List<Object?> get props => [email, totpCode];
}

final class AuthStudentRegisterRequested extends AuthEvent {
  const AuthStudentRegisterRequested({required this.input, this.completer});

  final StudentRegistrationInput input;
  final Completer<bool>? completer;
}

final class AuthUserUpdated extends AuthEvent {
  const AuthUserUpdated(this.user);

  final UserSummaryDto user;

  @override
  List<Object?> get props => [
    user.id,
    user.fullName,
    user.avatarUrl,
    user.idCardLocked,
  ];
}

final class AuthVerificationRefreshed extends AuthEvent {
  const AuthVerificationRefreshed({this.completer});

  final Completer<void>? completer;
}

final class AuthVerificationResubmitted extends AuthEvent {
  const AuthVerificationResubmitted({
    this.studentIdNumber,
    this.collegeIdBytes,
    this.filename,
    this.completer,
  });

  final String? studentIdNumber;
  final Uint8List? collegeIdBytes;
  final String? filename;
  final Completer<bool>? completer;
}

final class AuthSessionExpired extends AuthEvent {
  const AuthSessionExpired();
}

final class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested({this.completer});

  final Completer<void>? completer;
}

final class AuthDemoLoginRequested extends AuthEvent {
  const AuthDemoLoginRequested({required this.role, this.completer});

  final SaicDemoRole role;
  final Completer<bool>? completer;

  @override
  List<Object?> get props => [role];
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc({
    required AuthRepository repository,
    required this._tokenStorage,
    required this._database,
    required this._pushService,
    NetworkClient? networkClient,
    bool autoRestore = true,
  }) : _repo = repository,
       super(const AuthState.initializing()) {
    on<AuthRestoreRequested>(_onRestore, transformer: droppable());
    on<AuthLoginRequested>(_onLogin, transformer: droppable());
    on<AuthStudentRegisterRequested>(
      _onRegisterStudent,
      transformer: droppable(),
    );
    on<AuthUserUpdated>(_onUserUpdated);
    on<AuthVerificationRefreshed>(
      _onRefreshVerification,
      transformer: droppable(),
    );
    on<AuthVerificationResubmitted>(
      _onResubmitVerification,
      transformer: droppable(),
    );
    on<AuthSessionExpired>(_onSessionExpired, transformer: droppable());
    on<AuthLogoutRequested>(_onLogout, transformer: droppable());
    on<AuthDemoLoginRequested>(_onDemoLogin, transformer: droppable());

    _sessionExpiredSub = networkClient?.onSessionExpired.listen((_) {
      if (!isClosed) {
        add(const AuthSessionExpired());
      }
    });

    if (autoRestore) {
      add(const AuthRestoreRequested());
    }
  }

  final AuthRepository _repo;
  final SecureTokenStorage _tokenStorage;
  final AppDatabase _database;
  final PushNotificationService _pushService;
  StreamSubscription<void>? _sessionExpiredSub;

  /// Convenience async helpers matching prior ergonomic call sites while
  /// flowing strictly through BLoC events and concurrency transformers.
  Future<bool> login({
    required String email,
    required String password,
    String? totpCode,
  }) {
    final completer = Completer<bool>();
    add(
      AuthLoginRequested(
        email: email,
        password: password,
        totpCode: totpCode,
        completer: completer,
      ),
    );
    return completer.future;
  }

  Future<bool> registerStudent(StudentRegistrationInput input) {
    final completer = Completer<bool>();
    add(AuthStudentRegisterRequested(input: input, completer: completer));
    return completer.future;
  }

  Future<void> refreshVerificationStatus() {
    final completer = Completer<void>();
    add(AuthVerificationRefreshed(completer: completer));
    return completer.future;
  }

  Future<bool> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) {
    final completer = Completer<bool>();
    add(
      AuthVerificationResubmitted(
        studentIdNumber: studentIdNumber,
        collegeIdBytes: collegeIdBytes,
        filename: filename,
        completer: completer,
      ),
    );
    return completer.future;
  }

  Future<void> logout() {
    final completer = Completer<void>();
    add(AuthLogoutRequested(completer: completer));
    return completer.future;
  }

  /// Enters offline UI preview mode as Student or Teacher without verification.
  Future<bool> enterDemoMode(SaicDemoRole role) {
    final completer = Completer<bool>();
    add(AuthDemoLoginRequested(role: role, completer: completer));
    return completer.future;
  }

  Future<void> _clearUserCacheBestEffort(String? userId) async {
    if (userId == null || userId.isEmpty) return;
    try {
      await _database.clearUserCache(userId);
    } catch (_) {
      // Best-effort local cache teardown.
    }
  }

  Future<void> _onRestore(
    AuthRestoreRequested event,
    Emitter<AuthState> emit,
  ) async {
    // Hold the splash screen long enough for the native-to-Flutter building
    // reveal animation to be clearly visible on cold start.
    final isColdBoot = state.status == AuthSessionStatus.initializing;
    final splashHold = isColdBoot
        ? Future<void>.delayed(const Duration(milliseconds: 1350))
        : Future<void>.value();

    var hydratedFromCache = false;
    try {
      final results = await Future.wait<String?>([
        _tokenStorage.readAccessToken(),
        _tokenStorage.readCachedUserJson(),
      ]);
      final token = results[0];
      final cachedJson = results[1];
      if (token == null || token.isEmpty) {
        await splashHold;
        emit(const AuthState.unauthenticated());
        return;
      }
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = jsonDecode(cachedJson);
        if (decoded is Map<String, dynamic>) {
          final cachedUser = UserSummaryDto.fromJson(decoded);
          hydratedFromCache = true;
          await splashHold;
          emit(AuthState.authenticated(user: cachedUser));
        }
      }
    } catch (_) {
      // Fall through to network restore.
    }

    UserSummaryDto? user;
    try {
      user = await _repo.restoreSession();
    } on AuthFailure {
      await _clearUserCacheBestEffort(state.user?.id);
      await splashHold;
      emit(const AuthState.unauthenticated());
      return;
    }

    if (user == null) {
      if (!hydratedFromCache) {
        await splashHold;
        emit(const AuthState.unauthenticated());
      }
      return;
    }

    VerificationStatusDto? verStatus;
    if (user.isStudent) {
      try {
        verStatus = await _repo.fetchVerificationStatus();
      } catch (_) {
        verStatus = null;
      }
    }

    await splashHold;
    emit(AuthState.authenticated(user: user, verificationStatus: verStatus));
  }

  Future<void> _onLogin(
    AuthLoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(isBusy: true, errorMessage: null));
    try {
      final user = await _repo.login(
        email: event.email,
        password: event.password,
        totpCode: event.totpCode,
      );
      VerificationStatusDto? verStatus;
      if (user.isStudent) {
        try {
          verStatus = await _repo.fetchVerificationStatus();
        } catch (_) {
          verStatus = null;
        }
      }
      emit(AuthState.authenticated(user: user, verificationStatus: verStatus));
      event.completer?.complete(true);
    } on AuthFailure catch (failure) {
      emit(
        AuthState.unauthenticated(
          errorMessage: failure.message,
          errorCode: failure.code,
        ),
      );
      event.completer?.complete(false);
    } catch (_) {
      emit(
        const AuthState.unauthenticated(
          errorMessage:
              'Unable to complete sign-in. Check network connectivity.',
        ),
      );
      event.completer?.complete(false);
    }
  }

  Future<void> _onRegisterStudent(
    AuthStudentRegisterRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(isBusy: true, errorMessage: null));
    try {
      await _repo.registerStudent(event.input);
      final user = await _repo.login(
        email: event.input.email,
        password: event.input.password,
      );
      VerificationStatusDto? verStatus;
      try {
        verStatus = await _repo.fetchVerificationStatus();
      } catch (_) {
        verStatus = null;
      }
      emit(AuthState.authenticated(user: user, verificationStatus: verStatus));
      event.completer?.complete(true);
    } on AuthFailure catch (failure) {
      emit(state.copyWith(isBusy: false, errorMessage: failure.message));
      event.completer?.complete(false);
    } catch (_) {
      emit(
        state.copyWith(
          isBusy: false,
          errorMessage: 'Student registration failed.',
        ),
      );
      event.completer?.complete(false);
    }
  }

  Future<void> _onUserUpdated(
    AuthUserUpdated event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(user: event.user));
    try {
      await _tokenStorage.saveCachedUserJson(jsonEncode(event.user.toJson()));
    } catch (_) {
      // Cache persistence is best-effort.
    }
  }

  Future<void> _onRefreshVerification(
    AuthVerificationRefreshed event,
    Emitter<AuthState> emit,
  ) async {
    final currentUser = state.user;
    if (currentUser == null) {
      event.completer?.complete();
      return;
    }
    emit(state.copyWith(isBusy: true, errorMessage: null));
    try {
      final restored = await _repo.restoreSession();
      final verStatus = currentUser.isStudent
          ? await _repo.fetchVerificationStatus()
          : null;
      emit(
        AuthState.authenticated(
          user: restored ?? currentUser,
          verificationStatus: verStatus,
        ),
      );
    } on AuthFailure catch (failure) {
      emit(state.copyWith(isBusy: false, errorMessage: failure.message));
    } catch (_) {
      emit(
        state.copyWith(
          isBusy: false,
          errorMessage: 'Failed to refresh status.',
        ),
      );
    } finally {
      event.completer?.complete();
    }
  }

  Future<void> _onResubmitVerification(
    AuthVerificationResubmitted event,
    Emitter<AuthState> emit,
  ) async {
    final currentUser = state.user;
    if (currentUser == null) {
      event.completer?.complete(false);
      return;
    }
    emit(state.copyWith(isBusy: true, errorMessage: null));
    try {
      final verStatus = await _repo.resubmitVerification(
        studentIdNumber: event.studentIdNumber,
        collegeIdBytes: event.collegeIdBytes,
        filename: event.filename,
      );
      final restored = await _repo.restoreSession();
      emit(
        AuthState.authenticated(
          user: restored ?? currentUser,
          verificationStatus: verStatus,
        ),
      );
      event.completer?.complete(true);
    } on AuthFailure catch (failure) {
      emit(state.copyWith(isBusy: false, errorMessage: failure.message));
      event.completer?.complete(false);
    } catch (_) {
      emit(state.copyWith(isBusy: false, errorMessage: 'Resubmission failed.'));
      event.completer?.complete(false);
    }
  }

  Future<void> _onSessionExpired(
    AuthSessionExpired event,
    Emitter<AuthState> emit,
  ) async {
    await _clearUserCacheBestEffort(state.user?.id);
    if (state.status != AuthSessionStatus.unauthenticated) {
      emit(
        const AuthState.unauthenticated(
          errorMessage: 'Your session expired. Please sign in again.',
          errorCode: 'SESSION_EXPIRED',
        ),
      );
    }
  }

  Future<void> _onLogout(
    AuthLogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    final prevUserId = state.user?.id;
    final wasDemo = SaicDemoSession.isActive;
    SaicDemoSession.clear();
    if (!wasDemo) {
      try {
        await _pushService.unregisterOnLogout();
      } catch (_) {}
      await _repo.logout();
      await _clearUserCacheBestEffort(prevUserId);
    }
    emit(const AuthState.unauthenticated());
    event.completer?.complete();
  }

  Future<void> _onDemoLogin(
    AuthDemoLoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (!SaicDemoSession.enabled || !SaicDemoSession.activate(event.role)) {
      emit(
        const AuthState.unauthenticated(
          errorMessage: 'Demo mode is not available in this build.',
          errorCode: 'DEMO_DISABLED',
        ),
      );
      event.completer?.complete(false);
      return;
    }
    final demoUser = SaicDemoSession.userFor(event.role);
    emit(
      AuthState.authenticated(
        user: demoUser,
        verificationStatus: event.role == SaicDemoRole.student
            ? const VerificationStatusDto(
                accountStatus: 'VERIFIED',
                studentIdNumber: 'SIMT-2025-002',
                verifiedStudentIdNumber: 'SIMT-2025-002',
                latestStatus: 'VERIFIED',
              )
            : null,
      ),
    );
    event.completer?.complete(true);
  }

  @override
  Future<void> close() async {
    await _sessionExpiredSub?.cancel();
    return super.close();
  }
}
