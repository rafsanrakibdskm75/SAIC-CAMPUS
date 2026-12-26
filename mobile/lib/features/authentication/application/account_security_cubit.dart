import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/security/biometric_auth_service.dart';

class AccountSecurityState extends Equatable {
  const AccountSecurityState({
    this.loading = true,
    this.busy = false,
    this.sessions = const <Map<String, dynamic>>[],
    this.events = const <Map<String, dynamic>>[],
    this.bioEnrolled = false,
    this.mfaEnabled = false,
    this.mfaSecret,
    this.mfaOtpAuthUrl,
    this.statusMessage,
  });

  final bool loading;
  final bool busy;
  final List<Map<String, dynamic>> sessions;
  final List<Map<String, dynamic>> events;
  final bool bioEnrolled;
  final bool mfaEnabled;
  final String? mfaSecret;
  final String? mfaOtpAuthUrl;
  final String? statusMessage;

  AccountSecurityState copyWith({
    bool? loading,
    bool? busy,
    List<Map<String, dynamic>>? sessions,
    List<Map<String, dynamic>>? events,
    bool? bioEnrolled,
    bool? mfaEnabled,
    String? mfaSecret,
    bool clearMfaSetup = false,
    String? mfaOtpAuthUrl,
    String? statusMessage,
    bool clearStatus = false,
  }) {
    return AccountSecurityState(
      loading: loading ?? this.loading,
      busy: busy ?? this.busy,
      sessions: sessions ?? this.sessions,
      events: events ?? this.events,
      bioEnrolled: bioEnrolled ?? this.bioEnrolled,
      mfaEnabled: mfaEnabled ?? this.mfaEnabled,
      mfaSecret: clearMfaSetup ? null : (mfaSecret ?? this.mfaSecret),
      mfaOtpAuthUrl: clearMfaSetup ? null : (mfaOtpAuthUrl ?? this.mfaOtpAuthUrl),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }

  @override
  List<Object?> get props => [
    loading,
    busy,
    sessions.length,
    events.length,
    bioEnrolled,
    mfaEnabled,
    mfaSecret,
    statusMessage,
  ];
}

/// Manages active sessions, security events, biometric enrollment, 2FA TOTP,
/// and email verification cleanly outside the presentation layer.
class AccountSecurityCubit extends Cubit<AccountSecurityState> {
  AccountSecurityCubit({
    required this._dio,
    required this._biometricService,
  }) : super(const AccountSecurityState());

  final Dio _dio;
  final BiometricAuthService _biometricService;

  Future<void> initialize() async {
    await Future.wait([loadSessions(), loadBiometricStatus(), loadMfaStatus()]);
  }

  Future<void> loadBiometricStatus() async {
    final cred = await _biometricService.readBiometricCredential();
    if (!isClosed) {
      emit(state.copyWith(bioEnrolled: cred != null));
    }
  }

  Future<void> loadMfaStatus() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/auth/mfa/status');
      final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
      if (!isClosed) {
        emit(state.copyWith(mfaEnabled: data['enabled'] == true));
      }
    } catch (_) {}
  }

  Future<void> loadSessions() async {
    if (!isClosed) emit(state.copyWith(loading: true));
    try {
      final res = await _dio.get<Map<String, dynamic>>('/auth/sessions');
      final evRes = await _dio.get<Map<String, dynamic>>(
        '/auth/security-events',
      );
      final sessionsRaw =
          (res.data?['data']?['sessions'] as List<dynamic>?) ??
          const <dynamic>[];
      final eventsRaw =
          (evRes.data?['data']?['events'] as List<dynamic>?) ??
          const <dynamic>[];
      if (!isClosed) {
        emit(
          state.copyWith(
            loading: false,
            sessions: sessionsRaw
                .whereType<Map<dynamic, dynamic>>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList(),
            events: eventsRaw
                .whereType<Map<dynamic, dynamic>>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList(),
          ),
        );
      }
    } catch (_) {
      if (!isClosed) emit(state.copyWith(loading: false));
    }
  }

  Future<void> enableFingerprint() async {
    emit(state.copyWith(busy: true, clearStatus: true));
    final available = await _biometricService.isBiometricAvailable();
    if (!available) {
      emit(
        state.copyWith(
          busy: false,
          statusMessage:
              'Biometric hardware is not configured on this device.',
        ),
      );
      return;
    }
    final ok = await _biometricService.authenticate(
      reason: 'Confirm your fingerprint to enable quick login on SAIC CAMPUS',
    );
    if (!ok) {
      emit(
        state.copyWith(
          busy: false,
          statusMessage: 'Fingerprint verification cancelled.',
        ),
      );
      return;
    }
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/auth/biometric/enroll',
        data: const {'deviceLabel': 'SAIC Mobile App'},
      );
      final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
      final token = data['biometricToken'] as String?;
      final email = data['email'] as String?;
      if (token != null && email != null) {
        await _biometricService.saveBiometricCredential(
          email: email,
          token: token,
        );
      }
      if (!isClosed) {
        emit(
          state.copyWith(
            bioEnrolled: true,
            statusMessage:
                'Fingerprint login enabled! You can now sign in with your fingerprint.',
          ),
        );
      }
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          state.copyWith(
            statusMessage: 'Could not enable fingerprint login right now.',
          ),
        );
      }
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<void> disableFingerprint() async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      await _dio.delete<Map<String, dynamic>>('/auth/biometric/disable');
      await _biometricService.clearBiometricCredential();
      if (!isClosed) {
        emit(
          state.copyWith(
            bioEnrolled: false,
            statusMessage: 'Fingerprint login disabled.',
          ),
        );
      }
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          state.copyWith(
            statusMessage: 'Could not disable fingerprint login right now.',
          ),
        );
      }
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<void> beginMfaSetup() async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      final res = await _dio.post<Map<String, dynamic>>('/auth/mfa/setup');
      final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
      if (!isClosed) {
        emit(
          state.copyWith(
            mfaSecret: data['secret'] as String?,
            mfaOtpAuthUrl: data['otpauthUrl'] as String?,
          ),
        );
      }
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<bool> enableMfa(String code) async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/mfa/enable',
        data: {'code': code.trim()},
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            mfaEnabled: true,
            clearMfaSetup: true,
            statusMessage: 'Two-factor authentication is now active.',
          ),
        );
      }
      return true;
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<bool> disableMfa({required String password, String? code}) async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/mfa/disable',
        data: {
          'password': password,
          if (code != null && code.trim().isNotEmpty) 'code': code.trim(),
        },
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            mfaEnabled: false,
            clearMfaSetup: true,
            statusMessage: 'Two-factor authentication disabled.',
          ),
        );
      }
      return true;
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<void> resendEmailVerification() async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/auth/resend-verification',
      );
      final msg =
          (res.data?['data']?['message'] as String?) ??
          'Verification code sent to your email.';
      if (!isClosed) emit(state.copyWith(statusMessage: msg));
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<bool> verifyEmailCode(String code) async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/verify-email',
        data: {'code': code.trim()},
      );
      if (!isClosed) {
        emit(
          state.copyWith(statusMessage: 'Email address verified successfully!'),
        );
      }
      return true;
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<void> revokeSession(String sessionId) async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      await _dio.delete<void>('/auth/sessions/$sessionId');
      await loadSessions();
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  Future<bool> revokeAllSessions() async {
    emit(state.copyWith(busy: true, clearStatus: true));
    try {
      await _dio.post<void>('/auth/sessions/revoke-all');
      return true;
    } on DioException catch (err) {
      if (!isClosed) {
        emit(state.copyWith(statusMessage: classifyDioException(err).message));
      }
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }
}
