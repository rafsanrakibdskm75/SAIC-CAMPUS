import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_token_storage.dart';
import 'dns_failover_manager.dart';
import 'network_client.dart';
import 'network_config.dart';
import 'network_exceptions.dart';

/// Creates a centralized [Dio] instance wired with Smart DNS failover,
/// safe transient retries, and single-flight JWT refresh.
Dio createDioClient(
  SecureTokenStorage tokenStorage, {
  NetworkConfig? config,
  DnsFailoverManager? failoverManager,
}) {
  final resolvedConfig = config ?? NetworkConfig.defaults();
  final resolvedFailover =
      failoverManager ?? createDefaultDnsFailoverManager(resolvedConfig);
  return NetworkClient(
    config: resolvedConfig,
    failoverManager: resolvedFailover,
    tokenStorage: tokenStorage,
  ).dio;
}

/// Extracts a structured API error or classifies a [DioException] into a
/// user-safe `(message, code)` pair without exposing raw transport internals.
({String message, String code}) classifyDioException(DioException error) {
  final data = error.response?.data;
  if (data is Map<String, dynamic>) {
    final err = data['error'] as Map<String, dynamic>?;
    final msg = err?['message'] as String?;
    final code = err?['code'] as String? ?? 'REQUEST_FAILED';
    if (msg != null && msg.isNotEmpty) {
      return (message: msg, code: code);
    }
  }

  final inner = error.error;
  if (inner is NetworkException) {
    return (message: inner.message, code: inner.code);
  }

  if (NetworkErrorClassifier.isTlsCertificateError(error)) {
    return (
      message: 'SSL certificate verification failed.',
      code: 'BAD_CERTIFICATE',
    );
  }

  if (NetworkErrorClassifier.isDnsError(error)) {
    return (
      message: 'Unable to resolve server address. Please check your internet connection.',
      code: 'DNS_RESOLUTION_FAILED',
    );
  }

  switch (error.type) {
    case DioExceptionType.connectionTimeout:
      return (
        message: 'Connection timed out while reaching the server.',
        code: 'CONNECTION_TIMEOUT',
      );
    case DioExceptionType.sendTimeout:
      return (
        message: 'Request timed out while sending data.',
        code: 'SEND_TIMEOUT',
      );
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return (
        message: 'Server took too long to respond.',
        code: 'RECEIVE_TIMEOUT',
      );
    case DioExceptionType.connectionError:
      return (
        message: 'Unable to reach the server. Check network connectivity.',
        code: 'CONNECTION_ERROR',
      );
    case DioExceptionType.badCertificate:
      return (
        message: 'SSL certificate verification failed.',
        code: 'BAD_CERTIFICATE',
      );
    case DioExceptionType.cancel:
      return (message: 'Request was cancelled.', code: 'REQUEST_CANCELLED');
    case DioExceptionType.badResponse:
      final status = error.response?.statusCode;
      return (
        message: status != null
            ? 'Server returned an unexpected response ($status).'
            : 'Server returned an unexpected response.',
        code: 'BAD_RESPONSE',
      );
    case DioExceptionType.unknown:
      return (
        message: error.message ?? 'Network request failed.',
        code: 'NETWORK_ERROR',
      );
  }
}

final dioProvider = Provider<Dio>((ref) {
  return ref.watch(networkClientProvider).dio;
});
