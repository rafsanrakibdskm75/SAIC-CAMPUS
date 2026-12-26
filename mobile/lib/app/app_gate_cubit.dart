import 'dart:async';

import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/security/app_security_service.dart';

class MaintenanceStatus extends Equatable {
  const MaintenanceStatus({
    required this.enabled,
    required this.message,
    this.title = 'Scheduled Maintenance',
    this.eta = '',
    this.animation = 'orbit',
    this.media = '',
    this.mediaType = '',
  });

  final bool enabled;
  final String message;
  final String title;
  final String eta;
  final String animation;
  final String media;
  final String mediaType;

  static const MaintenanceStatus inactive = MaintenanceStatus(
    enabled: false,
    message: '',
  );

  @override
  List<Object?> get props => [enabled, message, title, eta, animation, media, mediaType];
}

class AppGateState extends Equatable {
  const AppGateState({
    this.securityReport = const AppSecurityReport(),
    this.maintenance = MaintenanceStatus.inactive,
  });

  final AppSecurityReport securityReport;
  final MaintenanceStatus maintenance;

  AppGateState copyWith({
    AppSecurityReport? securityReport,
    MaintenanceStatus? maintenance,
  }) {
    return AppGateState(
      securityReport: securityReport ?? this.securityReport,
      maintenance: maintenance ?? this.maintenance,
    );
  }

  @override
  List<Object?> get props => [
    securityReport.isRooted,
    securityReport.isEmulator,
    securityReport.isDebuggerAttached,
    securityReport.isDebuggable,
    securityReport.isTampered,
    maintenance,
  ];
}

/// Manages app-wide security integrity inspection & scheduled maintenance gate.
class AppGateCubit extends Cubit<AppGateState> {
  AppGateCubit({
    required this._securityService,
    required this._dio,
    bool autoCheck = true,
  }) : super(const AppGateState()) {
    if (autoCheck) {
      unawaited(checkAll());
    }
  }

  final AppSecurityService _securityService;
  final Dio _dio;

  Future<void> checkAll() async {
    await Future.wait([checkSecurity(), refreshMaintenance()]);
  }

  Future<void> checkSecurity() async {
    try {
      final report = await _securityService.inspect();
      if (!isClosed) {
        emit(state.copyWith(securityReport: report));
      }
    } catch (_) {
      // Non-blocking fallback.
    }
  }

  Future<void> refreshMaintenance() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/settings/public');
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data != null && data['maintenanceMode'] == true) {
        if (!isClosed) {
          emit(
            state.copyWith(
              maintenance: MaintenanceStatus(
                enabled: true,
                message:
                    (data['maintenanceMessage'] as String?) ??
                    'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.',
                title:
                    (data['maintenanceTitle'] as String?) ??
                    'Scheduled Maintenance',
                eta: (data['maintenanceEta'] as String?) ?? '',
                animation: (data['maintenanceAnimation'] as String?) ?? 'orbit',
                media: (data['maintenanceMedia'] as String?) ?? '',
                mediaType: (data['maintenanceMediaType'] as String?) ?? '',
              ),
            ),
          );
        }
        return;
      }
      if (!isClosed) {
        emit(state.copyWith(maintenance: MaintenanceStatus.inactive));
      }
    } catch (_) {
      // Non-blocking: keep app usable offline.
    }
  }
}
