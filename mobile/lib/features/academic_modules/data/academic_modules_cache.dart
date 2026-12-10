import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../authentication/data/auth_repository.dart';

/// Owns offline persistence and fallback for the student's cached resources.
class AcademicModulesCache {
  AcademicModulesCache(this._dio, this._db);

  final Dio _dio;
  final AppDatabase? _db;

  static const Duration _routineCacheTtl = Duration(hours: 24);
  static const Duration _attendanceCacheTtl = Duration(hours: 6);
  static const Duration _noticesCacheTtl = Duration(hours: 6);

  bool _isNetworkFallbackEligible(DioException error) {
    if (error.response != null) {
      return false;
    }
    return error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.unknown;
  }

  Never _rethrow(DioException error) {
    final classified = classifyDioException(error);
    throw AuthFailure(classified.message, code: classified.code);
  }

  List<dynamic> _extractList(Object? rawData) {
    if (rawData is List<dynamic>) return rawData;
    if (rawData is Map<String, dynamic>) {
      final items = rawData['items'];
      if (items is List<dynamic>) return items;
    }
    return const <dynamic>[];
  }

  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  ) async {
    final key = AppDatabase.scopedKey(userId, 'routine');
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/routine');
      final raw = _extractList(res.data?['data']);
      final items = raw
          .whereType<Map<String, dynamic>>()
          .map(RoutineEntryDto.fromJson)
          .toList();
      if (_db != null && userId.isNotEmpty) {
        await _db.upsertCacheEntry(
          cacheKey: key,
          payloadJson: jsonEncode(raw),
          cachedAtUtc: DateTime.now().toUtc(),
        );
      }
      return CachedResourceResult<List<RoutineEntryDto>>(data: items);
    } on DioException catch (e) {
      if (_db != null && userId.isNotEmpty && _isNetworkFallbackEligible(e)) {
        final cached = await _db.readValidCacheEntry(
          key,
          ttl: _routineCacheTtl,
        );
        if (cached != null) {
          final raw = jsonDecode(cached.payloadJson) as List<dynamic>;
          return CachedResourceResult<List<RoutineEntryDto>>(
            data: raw
                .whereType<Map<String, dynamic>>()
                .map(RoutineEntryDto.fromJson)
                .toList(),
            isFromCache: true,
            cachedAtUtc: cached.cachedAtUtc,
          );
        }
      }
      _rethrow(e);
    }
  }

  Future<CachedResourceResult<StudentAttendanceSummaryDto>>
  fetchStudentAttendanceCached(String userId) async {
    final key = AppDatabase.scopedKey(userId, 'attendance');
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/students/me/attendance',
      );
      final data =
          res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      final parsed = StudentAttendanceSummaryDto.fromJson(data);
      if (_db != null && userId.isNotEmpty) {
        await _db.upsertCacheEntry(
          cacheKey: key,
          payloadJson: jsonEncode(data),
          cachedAtUtc: DateTime.now().toUtc(),
        );
      }
      return CachedResourceResult<StudentAttendanceSummaryDto>(data: parsed);
    } on DioException catch (e) {
      if (_db != null && userId.isNotEmpty && _isNetworkFallbackEligible(e)) {
        final cached = await _db.readValidCacheEntry(
          key,
          ttl: _attendanceCacheTtl,
        );
        if (cached != null) {
          final data = jsonDecode(cached.payloadJson) as Map<String, dynamic>;
          return CachedResourceResult<StudentAttendanceSummaryDto>(
            data: StudentAttendanceSummaryDto.fromJson(data),
            isFromCache: true,
            cachedAtUtc: cached.cachedAtUtc,
          );
        }
      }
      _rethrow(e);
    }
  }

  Future<CachedResourceResult<List<NoticeDto>>> fetchStudentNoticesCached(
    String userId,
  ) async {
    final key = AppDatabase.scopedKey(userId, 'notices');
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/notices');
      final raw = _extractList(res.data?['data']);
      final items = raw
          .whereType<Map<String, dynamic>>()
          .map(NoticeDto.fromJson)
          .toList();
      if (_db != null && userId.isNotEmpty) {
        await _db.upsertCacheEntry(
          cacheKey: key,
          payloadJson: jsonEncode(raw),
          cachedAtUtc: DateTime.now().toUtc(),
        );
      }
      return CachedResourceResult<List<NoticeDto>>(data: items);
    } on DioException catch (e) {
      if (_db != null && userId.isNotEmpty && _isNetworkFallbackEligible(e)) {
        final cached = await _db.readValidCacheEntry(
          key,
          ttl: _noticesCacheTtl,
        );
        if (cached != null) {
          final raw = jsonDecode(cached.payloadJson) as List<dynamic>;
          return CachedResourceResult<List<NoticeDto>>(
            data: raw
                .whereType<Map<String, dynamic>>()
                .map(NoticeDto.fromJson)
                .toList(),
            isFromCache: true,
            cachedAtUtc: cached.cachedAtUtc,
          );
        }
      }
      _rethrow(e);
    }
  }
}
