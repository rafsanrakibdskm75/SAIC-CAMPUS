import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../../authentication/data/auth_repository.dart';
import 'campus_services_dtos.dart';

abstract interface class CampusServicesRepository {
  Future<StudentFeesResponseDto> fetchStudentFees({required String userId});

  Future<StudentLibraryResponseDto> fetchStudentLibrary({
    required String userId,
    String search = '',
  });

  Future<StudentTransportResponseDto> fetchStudentTransport({
    required String userId,
  });

  Future<StudentRequestsResponseDto> fetchStudentRequests({
    required String userId,
  });

  Future<StudentLeaveRequestDto> submitLeaveRequest({
    required String leaveType,
    required String fromDate,
    required String toDate,
    required String reason,
  });

  Future<void> cancelLeaveRequest(String leaveId);
}

class ApiCampusServicesRepository implements CampusServicesRepository {
  ApiCampusServicesRepository(this._dio, this._database);

  final Dio _dio;
  final AppDatabase _database;

  static const Duration _cacheTtl = Duration(hours: 12);

  bool _isOfflineError(DioException err) {
    return err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout;
  }

  Never _rethrow(DioException error) {
    final classified = classifyDioException(error);
    throw AuthFailure(classified.message, code: classified.code);
  }

  Future<Map<String, dynamic>?> _readCache(String userId, String resource) async {
    if (userId.isEmpty) return null;
    try {
      final entry = await _database.readValidCacheEntry(
        AppDatabase.scopedKey(userId, resource),
        ttl: _cacheTtl,
      );
      if (entry == null) return null;
      final decoded = jsonDecode(entry.payloadJson);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(
    String userId,
    String resource,
    Map<String, dynamic> payload,
  ) async {
    if (userId.isEmpty) return;
    try {
      await _database.upsertCacheEntry(
        cacheKey: AppDatabase.scopedKey(userId, resource),
        payloadJson: jsonEncode(payload),
        cachedAtUtc: DateTime.now().toUtc(),
      );
    } catch (_) {
      // Cache persistence is best-effort.
    }
  }

  @override
  Future<StudentFeesResponseDto> fetchStudentFees({
    required String userId,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/fees');
      final data =
          res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      final parsed = StudentFeesResponseDto.fromJson(data);
      await _writeCache(userId, 'student_fees', parsed.toJson());
      return parsed;
    } on DioException catch (err) {
      if (_isOfflineError(err)) {
        final cached = await _readCache(userId, 'student_fees');
        if (cached != null) {
          return StudentFeesResponseDto.fromJson(cached, isFromCache: true);
        }
      }
      _rethrow(err);
    }
  }

  @override
  Future<StudentLibraryResponseDto> fetchStudentLibrary({
    required String userId,
    String search = '',
  }) async {
    final trimmed = search.trim();
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/students/me/library',
        queryParameters: trimmed.isNotEmpty
            ? <String, dynamic>{'search': trimmed}
            : null,
      );
      final data =
          res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      final parsed = StudentLibraryResponseDto.fromJson(data);
      if (trimmed.isEmpty) {
        await _writeCache(userId, 'student_library', parsed.toJson());
      }
      return parsed;
    } on DioException catch (err) {
      if (_isOfflineError(err) && trimmed.isEmpty) {
        final cached = await _readCache(userId, 'student_library');
        if (cached != null) {
          return StudentLibraryResponseDto.fromJson(cached, isFromCache: true);
        }
      }
      _rethrow(err);
    }
  }

  @override
  Future<StudentTransportResponseDto> fetchStudentTransport({
    required String userId,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/students/me/transport',
      );
      final data =
          res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      final parsed = StudentTransportResponseDto.fromJson(data);
      await _writeCache(userId, 'student_transport', parsed.toJson());
      return parsed;
    } on DioException catch (err) {
      if (_isOfflineError(err)) {
        final cached = await _readCache(userId, 'student_transport');
        if (cached != null) {
          return StudentTransportResponseDto.fromJson(
            cached,
            isFromCache: true,
          );
        }
      }
      _rethrow(err);
    }
  }

  @override
  Future<StudentRequestsResponseDto> fetchStudentRequests({
    required String userId,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/requests');
      final data =
          res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      final parsed = StudentRequestsResponseDto.fromJson(data);
      await _writeCache(userId, 'student_requests', parsed.toJson());
      return parsed;
    } on DioException catch (err) {
      if (_isOfflineError(err)) {
        final cached = await _readCache(userId, 'student_requests');
        if (cached != null) {
          return StudentRequestsResponseDto.fromJson(cached, isFromCache: true);
        }
      }
      _rethrow(err);
    }
  }

  @override
  Future<StudentLeaveRequestDto> submitLeaveRequest({
    required String leaveType,
    required String fromDate,
    required String toDate,
    required String reason,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/students/me/requests/leave',
        data: <String, dynamic>{
          'leaveType': leaveType,
          'fromDate': fromDate,
          'toDate': toDate,
          'reason': reason,
        },
      );
      final data =
          res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      return StudentLeaveRequestDto.fromJson(data);
    } on DioException catch (err) {
      _rethrow(err);
    }
  }

  @override
  Future<void> cancelLeaveRequest(String leaveId) async {
    try {
      await _dio.delete<Map<String, dynamic>>(
        '/students/me/requests/leave/$leaveId',
      );
    } on DioException catch (err) {
      _rethrow(err);
    }
  }
}
