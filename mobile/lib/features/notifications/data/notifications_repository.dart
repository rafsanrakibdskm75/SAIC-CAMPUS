import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/dto/notification_dtos.dart';

class NotificationsRepository {
  NotificationsRepository(this._dio, this._db);

  final Dio _dio;
  final AppDatabase _db;

  static const Duration _cacheTtl = Duration(hours: 12);

  Future<NotificationListResponseDto> fetchNotifications({
    required String userId,
    bool unreadOnly = false,
    int page = 1,
    int limit = 30,
  }) async {
    final cacheKey = AppDatabase.scopedKey(userId, 'notifications_p$page');
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/notifications',
        queryParameters: <String, dynamic>{
          if (unreadOnly) 'unreadOnly': true,
          'page': page,
          'limit': limit,
        },
      );
      final data = response.data?['data'] as Map<String, dynamic>? ?? const {};
      final parsed = NotificationListResponseDto.fromJson(data);
      if (userId.isNotEmpty && !unreadOnly && page == 1) {
        await _db.upsertCacheEntry(
          cacheKey: cacheKey,
          payloadJson: jsonEncode(<String, dynamic>{
            'items': parsed.items.map((e) => e.toJson()).toList(),
            'unreadCount': parsed.unreadCount,
            'total': parsed.total,
          }),
          cachedAtUtc: DateTime.now().toUtc(),
        );
      }
      return parsed;
    } on DioException catch (error) {
      final isConnectivityError =
          error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout;
      if (isConnectivityError && userId.isNotEmpty && !unreadOnly && page == 1) {
        final cached = await _db.readValidCacheEntry(cacheKey, ttl: _cacheTtl);
        if (cached != null) {
          final decoded = jsonDecode(cached.payloadJson) as Map<String, dynamic>;
          final parsed = NotificationListResponseDto.fromJson(decoded);
          return NotificationListResponseDto(
            items: parsed.items,
            unreadCount: parsed.unreadCount,
            total: parsed.total,
            isFromCache: true,
          );
        }
      }
      rethrow;
    }
  }

  Future<int> fetchUnreadCount() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/notifications/unread-count',
    );
    final data = response.data?['data'] as Map<String, dynamic>? ?? const {};
    return (data['unreadCount'] as num?)?.toInt() ?? 0;
  }

  Future<void> markRead(String notificationId) async {
    await _dio.patch<void>('/notifications/$notificationId/read');
  }

  Future<void> markAllRead() async {
    await _dio.post<void>('/notifications/read-all');
  }

  List<dynamic> _extractPreferencesList(Object? rawData) {
    if (rawData is List<dynamic>) return rawData;
    if (rawData is Map<String, dynamic>) {
      final prefs = rawData['preferences'] ?? rawData['items'];
      if (prefs is List<dynamic>) return prefs;
    }
    return const <dynamic>[];
  }

  Future<List<NotificationPreferenceDto>> fetchPreferences() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/notifications/preferences',
    );
    final raw = _extractPreferencesList(response.data?['data']);
    return raw
        .whereType<Map<String, dynamic>>()
        .map(NotificationPreferenceDto.fromJson)
        .toList();
  }

  Future<List<NotificationPreferenceDto>> updatePreferences(
    List<NotificationPreferenceDto> preferences,
  ) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/notifications/preferences',
      data: <String, dynamic>{
        'preferences': preferences.map((p) => p.toJson()).toList(),
      },
    );
    final raw = _extractPreferencesList(response.data?['data']);
    if (raw.isEmpty) {
      return preferences;
    }
    return raw
        .whereType<Map<String, dynamic>>()
        .map(NotificationPreferenceDto.fromJson)
        .toList();
  }

  Future<void> registerDevice({
    required String platform,
    required String token,
    String? deviceLabel,
  }) async {
    await _dio.post<void>(
      '/notifications/devices',
      data: <String, dynamic>{
        'platform': platform,
        'token': token,
        if (deviceLabel != null && deviceLabel.isNotEmpty)
          'deviceLabel': deviceLabel,
      },
    );
  }

  Future<void> unregisterDeviceByToken(String token) async {
    await _dio.post<void>(
      '/notifications/devices/unregister',
      data: <String, dynamic>{'token': token},
    );
  }
}
