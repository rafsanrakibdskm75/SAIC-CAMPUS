import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// Generic client for the blueprint backend modules (teacher/admin/
/// superadmin). Responses use the standard {success, data} envelope;
/// payloads are returned as dynamic maps/lists for generic rendering.
class BlueprintApi {
  BlueprintApi(this._dio);

  final Dio _dio;

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: query,
    );
    return res.data?['data'];
  }

  Future<dynamic> post(String path, [Map<String, dynamic>? body]) async {
    final res = await _dio.post<Map<String, dynamic>>(path, data: body);
    return res.data?['data'];
  }

  Future<dynamic> put(String path, [Map<String, dynamic>? body]) async {
    final res = await _dio.put<Map<String, dynamic>>(path, data: body);
    return res.data?['data'];
  }

  Future<dynamic> delete(String path) async {
    final res = await _dio.delete<Map<String, dynamic>>(path);
    return res.data?['data'];
  }

  Future<dynamic> postForm(String path, FormData form) async {
    final res = await _dio.post<Map<String, dynamic>>(path, data: form);
    return res.data?['data'];
  }
}

final blueprintApiProvider = Provider<BlueprintApi>((ref) {
  return BlueprintApi(ref.watch(dioProvider));
});

/// Extracts a list from common envelope shapes: a bare list, or a map
/// holding items/data/`<key>`.
List<Map<String, dynamic>> bpList(
  dynamic data, [
  List<String> keys = const [],
]) {
  if (data is List) {
    return data.whereType<Map<String, dynamic>>().toList();
  }
  if (data is Map<String, dynamic>) {
    for (final key in [...keys, 'items', 'data', 'results']) {
      final value = data[key];
      if (value is List) {
        return value.whereType<Map<String, dynamic>>().toList();
      }
    }
  }
  return const [];
}

Map<String, dynamic> bpMap(dynamic data) =>
    data is Map<String, dynamic> ? data : const {};

String bpStr(
  Map<String, dynamic> m,
  List<String> keys, [
  String fallback = '',
]) {
  for (final key in keys) {
    final value = m[key];
    if (value != null && '$value'.trim().isNotEmpty) return '$value';
  }
  return fallback;
}

String bpError(Object error) {
  if (error is DioException) {
    final classified = classifyDioException(error);
    return classified.message;
  }
  return error.toString();
}
