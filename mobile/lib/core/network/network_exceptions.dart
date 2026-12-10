import 'dart:async';

import 'package:dio/dio.dart';

/// Base class for structured networking failures surfaced by the network layer.
abstract class NetworkException implements Exception {
  const NetworkException({
    required this.code,
    required this.message,
    this.isRetryable = false,
    this.cause,
  });

  final String code;
  final String message;
  final bool isRetryable;
  final Object? cause;

  @override
  String toString() => '$code: $message';
}

/// Thrown when all configured DNS resolution layers fail to resolve a host.
class DnsResolutionException extends NetworkException {
  const DnsResolutionException({
    required this.host,
    required super.message,
    super.code = 'DNS_RESOLUTION_FAILED',
    super.isRetryable = true,
    super.cause,
  });

  final String host;
}

/// Thrown when the device has no active network connectivity.
class NetworkOfflineException extends NetworkException {
  const NetworkOfflineException({
    super.message = 'No internet connection. Please check Wi-Fi or mobile data.',
    super.code = 'NETWORK_OFFLINE',
    super.isRetryable = false,
    super.cause,
  });
}

/// Thrown when TLS certificate validation or hostname verification fails.
/// Never retryable and never bypassed.
class TlsCertificateException extends NetworkException {
  const TlsCertificateException({
    super.message = 'SSL certificate verification failed.',
    super.code = 'BAD_CERTIFICATE',
    super.isRetryable = false,
    super.cause,
  });
}

/// Thrown when an API request times out.
class ApiTimeoutException extends NetworkException {
  const ApiTimeoutException({
    super.message = 'Connection timed out while reaching the server.',
    super.code = 'CONNECTION_TIMEOUT',
    super.isRetryable = true,
    super.cause,
  });
}

/// Thrown when the backend returns 502/503/504 or refuses connections.
class BackendUnavailableException extends NetworkException {
  const BackendUnavailableException({
    this.statusCode,
    super.message = 'Service is temporarily unavailable. Please try again shortly.',
    super.code = 'BACKEND_UNAVAILABLE',
    super.isRetryable = true,
    super.cause,
  });

  final int? statusCode;
}

/// Utilities for classifying DNS, TLS, and transient transport errors without
/// leaking sensitive headers, credentials, or tokens in logs.
abstract final class NetworkErrorClassifier {
  static bool isDnsError(Object? error) {
    if (error == null) return false;
    if (error is DnsResolutionException) return true;
    if (error is DioException) {
      if (error.error is DnsResolutionException) return true;
      if (error.type == DioExceptionType.badCertificate) return false;
      if (isDnsError(error.error)) return true;
      final msg = (error.message ?? '').toLowerCase();
      return _matchesDnsPattern(msg);
    }
    return _matchesDnsPattern(error.toString().toLowerCase());
  }

  static bool isTlsCertificateError(Object? error) {
    if (error == null) return false;
    if (error is TlsCertificateException) return true;
    if (error is DioException) {
      if (error.type == DioExceptionType.badCertificate) return true;
      return isTlsCertificateError(error.error);
    }
    final text = error.toString().toLowerCase();
    return text.contains('handshakeexception') ||
        text.contains('certificate_verify_failed') ||
        text.contains('bad certificate') ||
        text.contains('tls');
  }

  static bool isTimeoutError(Object? error) {
    if (error is ApiTimeoutException || error is TimeoutException) return true;
    if (error is DioException) {
      return error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout;
    }
    return false;
  }

  static bool _matchesDnsPattern(String lowerMessage) {
    return lowerMessage.contains('failed host lookup') ||
        lowerMessage.contains('no address associated with hostname') ||
        lowerMessage.contains('nodename nor servname provided') ||
        lowerMessage.contains('temporary failure in name resolution') ||
        lowerMessage.contains('could not resolve host') ||
        lowerMessage.contains('dns_resolution_failed') ||
        lowerMessage.contains('name or service not known') ||
        lowerMessage.contains('getaddrinfo');
  }

  /// Redacts query parameters and never includes headers or request bodies.
  static String sanitizeUriForLog(Uri uri) {
    return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}${uri.path}';
  }
}
