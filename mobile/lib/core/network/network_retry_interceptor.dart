import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import 'dns_failover_manager.dart';
import 'network_config.dart';
import 'network_exceptions.dart';

/// Dio interceptor implementing intelligent DNS recovery and safe retries:
/// - Attaches an `Idempotency-Key` header on mutating requests (`POST`, `PUT`,
///   `PATCH`) when not already provided, so retries never create duplicates.
/// - Never retries TLS/certificate errors, 4xx client errors, cancellations, or
///   unsafe non-idempotent requests after a response/write timeout.
/// - Retries DNS failures and safe transient connection/502/503/504 errors with
///   exponential backoff + jitter, triggering [DnsFailoverManager] recovery.
class NetworkRetryInterceptor extends Interceptor {
  NetworkRetryInterceptor({
    required this.dio,
    required this.config,
    required this.failoverManager,
    Future<void> Function(Duration delay)? sleepFn,
    Random? random,
  }) : _sleep = sleepFn ?? Future<void>.delayed,
       _random = random ?? Random();

  static const String retryAttemptExtraKey = '_saicRetryAttempt';
  static const String idempotencyHeader = 'Idempotency-Key';
  static const String idempotentExtraKey = '_saicAllowMutationRetry';

  static const Set<String> _safeIdempotentMethods = <String>{
    'GET',
    'HEAD',
    'OPTIONS',
  };

  static const Set<String> _mutatingMethods = <String>{
    'POST',
    'PUT',
    'PATCH',
  };

  final Dio dio;
  final NetworkConfig config;
  final DnsFailoverManager failoverManager;
  final Future<void> Function(Duration delay) _sleep;
  final Random _random;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final method = options.method.toUpperCase();
    if (_mutatingMethods.contains(method) &&
        !options.headers.containsKey(idempotencyHeader) &&
        !options.headers.containsKey(idempotencyHeader.toLowerCase())) {
      options.headers[idempotencyHeader] = _generateIdempotencyKey();
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final attempt = (request.extra[retryAttemptExtraKey] as int?) ?? 0;

    if (!_shouldRetry(err, attempt)) {
      handler.next(err);
      return;
    }

    // Check connectivity before wasting retries while completely offline.
    final connectivity = await failoverManager.connectivityMonitor.refresh();
    if (!connectivity.isOnline) {
      handler.next(
        DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
          error: const NetworkOfflineException(),
          message: const NetworkOfflineException().message,
        ),
      );
      return;
    }

    final isDnsOrConnect =
        NetworkErrorClassifier.isDnsError(err) ||
        err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout;

    if (isDnsOrConnect) {
      try {
        await failoverManager.recoverFromDnsFailure(request.uri.host);
      } catch (dnsError) {
        if (attempt + 1 >= config.maxRetryAttempts) {
          handler.next(
            DioException(
              requestOptions: request,
              type: DioExceptionType.connectionError,
              error: dnsError,
              message: dnsError.toString(),
            ),
          );
          return;
        }
      }
    }

    final delay = _computeBackoff(attempt);
    await _sleep(delay);

    request.extra[retryAttemptExtraKey] = attempt + 1;

    try {
      final response = await dio.fetch<dynamic>(request);
      handler.resolve(response);
    } on DioException catch (retryError) {
      handler.next(retryError);
    } catch (unexpected) {
      handler.next(
        DioException(
          requestOptions: request,
          type: DioExceptionType.unknown,
          error: unexpected,
        ),
      );
    }
  }

  bool _shouldRetry(DioException err, int currentAttempt) {
    if (currentAttempt >= config.maxRetryAttempts) return false;
    if (err.type == DioExceptionType.cancel) return false;

    // Security: NEVER retry TLS certificate / handshake errors.
    if (NetworkErrorClassifier.isTlsCertificateError(err)) return false;

    // Do not retry health check probes recursively.
    if (err.requestOptions.extra['_saicHealthCheck'] == true) return false;

    final method = err.requestOptions.method.toUpperCase();
    final isSafeMethod = _safeIdempotentMethods.contains(method);
    final allowMutationRetry =
        err.requestOptions.extra[idempotentExtraKey] == true;

    // DNS failure happens BEFORE any TCP socket is connected or HTTP bytes
    // are sent, so retrying cannot duplicate a server-side transaction.
    if (NetworkErrorClassifier.isDnsError(err)) {
      return true;
    }

    // Connection timeout / connection refused also occur before HTTP payload
    // transmission completes; safe for idempotent methods and pre-connect
    // mutations when guarded by Idempotency-Key.
    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.connectionError) {
      return isSafeMethod || allowMutationRetry || _hasIdempotencyKey(err.requestOptions);
    }

    // Receive/send timeouts or 502/503/504 MAY have reached the server.
    // ONLY retry safe read-only methods (GET/HEAD/OPTIONS) or explicitly
    // opted-in idempotent mutations to prevent duplicate transactions.
    if (err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout) {
      return isSafeMethod || allowMutationRetry;
    }

    if (err.type == DioExceptionType.badResponse) {
      final status = err.response?.statusCode;
      if (status == 502 || status == 503 || status == 504) {
        return isSafeMethod || allowMutationRetry;
      }
      return false;
    }

    return false;
  }

  bool _hasIdempotencyKey(RequestOptions options) {
    final val =
        options.headers[idempotencyHeader] ??
        options.headers[idempotencyHeader.toLowerCase()];
    return val is String && val.trim().isNotEmpty;
  }

  Duration _computeBackoff(int attempt) {
    final baseMs = config.initialRetryBackoff.inMilliseconds * (1 << attempt);
    final cappedMs = min(baseMs, config.maxRetryBackoff.inMilliseconds);
    final jitterMs = _random.nextInt(max(1, (cappedMs * 0.25).round()));
    return Duration(milliseconds: cappedMs + jitterMs);
  }

  String _generateIdempotencyKey() {
    final ts = DateTime.now().toUtc().microsecondsSinceEpoch.toRadixString(36);
    final randA = _random.nextInt(1 << 30).toRadixString(36);
    final randB = _random.nextInt(1 << 30).toRadixString(36);
    return 'saic-$ts-$randA-$randB';
  }
}
