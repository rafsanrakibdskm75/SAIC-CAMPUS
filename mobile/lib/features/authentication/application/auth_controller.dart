import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/storage/secure_token_storage.dart';
import '../../notifications/application/push_notification_service.dart';
import '../data/auth_repository.dart';

enum AuthSessionStatus { initializing, unauthenticated, authenticated }

@immutable
class AuthState {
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
}

class AuthController extends Notifier<AuthState> {
  bool _restoreScheduled = false;

  @override
  AuthState build() {
    if (!_restoreScheduled) {
      _restoreScheduled = true;
      Future.microtask(restoreSession);
    }
    return const AuthState.initializing();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> restoreSession() async {
    // Fast-path: hydrate immediately from hardware-backed cached user if a token exists
    // so the splash screen exits in <100ms, then refresh /auth/me silently in the background.
    bool hydratedFromCache = false;
    try {
      final storage = ref.read(secureTokenStorageProvider);
      final results = await Future.wait<String?>([
        storage.readAccessToken(),
        storage.readCachedUserJson(),
      ]);
      final token = results[0];
      final cachedJson = results[1];
      if (token == null || token.isEmpty) {
        if (!ref.mounted) return;
        state = const AuthState.unauthenticated();
        return;
      }
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = jsonDecode(cachedJson);
        if (decoded is Map<String, dynamic>) {
          final cachedUser = UserSummaryDto.fromJson(decoded);
          if (!ref.mounted) return;
          hydratedFromCache = true;
          state = AuthState.authenticated(user: cachedUser);
        }
      }
    } catch (_) {
      // Ignore cache read issues and fall back to network restore.
    }

    final user = await _repo.restoreSession();
    if (!ref.mounted) {
      return;
    }
    if (user == null) {
      if (!hydratedFromCache) {
        state = const AuthState.unauthenticated();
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

    if (!ref.mounted) return;
    state = AuthState.authenticated(user: user, verificationStatus: verStatus);
  }

  Future<bool> login({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    state = state.copyWith(isBusy: true, errorMessage: null);
    try {
      final user = await _repo.login(
        email: email,
        password: password,
        totpCode: totpCode,
      );
      VerificationStatusDto? verStatus;
      if (user.isStudent) {
        try {
          verStatus = await _repo.fetchVerificationStatus();
        } catch (_) {
          verStatus = null;
        }
      }
      state = AuthState.authenticated(
        user: user,
        verificationStatus: verStatus,
      );
      return true;
    } on AuthFailure catch (failure) {
      state = AuthState.unauthenticated(
        errorMessage: failure.message,
        errorCode: failure.code,
      );
      return false;
    } catch (_) {
      state = const AuthState.unauthenticated(
        errorMessage: 'Unable to complete sign-in. Check network connectivity.',
      );
      return false;
    }
  }

  Future<bool> registerStudent(StudentRegistrationInput input) async {
    state = state.copyWith(isBusy: true, errorMessage: null);
    try {
      await _repo.registerStudent(input);
      final user = await _repo.login(
        email: input.email,
        password: input.password,
      );
      VerificationStatusDto? verStatus;
      try {
        verStatus = await _repo.fetchVerificationStatus();
      } catch (_) {
        verStatus = null;
      }
      state = AuthState.authenticated(
        user: user,
        verificationStatus: verStatus,
      );
      return true;
    } on AuthFailure catch (failure) {
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Student registration failed.',
      );
      return false;
    }
  }

  /// Immediately updates the authenticated user in memory and local cache
  /// (for example after uploading or removing a profile picture).
  Future<void> updateCurrentUser(UserSummaryDto user) async {
    state = state.copyWith(user: user);
    try {
      await ref
          .read(secureTokenStorageProvider)
          .saveCachedUserJson(jsonEncode(user.toJson()));
    } catch (_) {
      // Cache persistence is best-effort; in-memory state stays authoritative.
    }
  }

  Future<void> refreshVerificationStatus() async {
    final currentUser = state.user;
    if (currentUser == null) return;
    state = state.copyWith(isBusy: true, errorMessage: null);
    try {
      final restored = await _repo.restoreSession();
      final verStatus = currentUser.isStudent
          ? await _repo.fetchVerificationStatus()
          : null;
      state = AuthState.authenticated(
        user: restored ?? currentUser,
        verificationStatus: verStatus,
      );
    } on AuthFailure catch (failure) {
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
    } catch (_) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Failed to refresh status.',
      );
    }
  }

  Future<bool> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) async {
    final currentUser = state.user;
    if (currentUser == null) return false;
    state = state.copyWith(isBusy: true, errorMessage: null);
    try {
      final verStatus = await _repo.resubmitVerification(
        studentIdNumber: studentIdNumber,
        collegeIdBytes: collegeIdBytes,
        filename: filename,
      );
      final restored = await _repo.restoreSession();
      state = AuthState.authenticated(
        user: restored ?? currentUser,
        verificationStatus: verStatus,
      );
      return true;
    } on AuthFailure catch (failure) {
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Resubmission failed.',
      );
      return false;
    }
  }

  Future<void> logout() async {
    await ref.read(pushNotificationServiceProvider).unregisterOnLogout();
    await _repo.logout();
    state = const AuthState.unauthenticated();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
