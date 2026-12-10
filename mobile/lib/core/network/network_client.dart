import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_token_storage.dart';
import 'dns_cache.dart';
import 'dns_failover_manager.dart';
import 'dns_health_monitor.dart';
import 'network_adapter_stub.dart'
    if (dart.library.io) 'network_adapter_io.dart';
import 'network_config.dart';
import 'network_connectivity_monitor.dart';
import 'network_retry_interceptor.dart';
import 'smart_dns_resolver.dart';

class _SingleFlightRefreshCoordinator {
  Completer<bool>? _inFlight;

  Future<bool> refresh(
    Dio dio,
    SecureTokenStorage tokenStorage,
    DnsFailoverManager failoverManager,
    NetworkConfig config,
  ) async {
    final existing = _inFlight;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<bool>();
    _inFlight = completer;

    try {
      final refreshToken = await tokenStorage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete(false);
        return false;
      }

      final refreshDio = Dio(
        BaseOptions(
          baseUrl: dio.options.baseUrl,
          connectTimeout: config.connectTimeout,
          receiveTimeout: config.receiveTimeout,
          sendTimeout: config.sendTimeout,
          headers: const <String, dynamic>{
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
        ),
      );

      // Preserve Smart DNS failover on token refresh requests as well,
      // while keeping custom mock adapters intact during tests.
      if (dio.httpClientAdapter.runtimeType.toString().contains('IOHttpClientAdapter') ||
          dio.httpClientAdapter.runtimeType.toString().contains('BrowserHttpClientAdapter')) {
        platformConfigureDioAdapter(refreshDio, failoverManager, config);
      } else {
        refreshDio.httpClientAdapter = dio.httpClientAdapter;
      }

      final response = await refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: <String, dynamic>{'refreshToken': refreshToken},
      );
      final body = response.data;
      final data = body?['data'] as Map<String, dynamic>?;
      final nextAccess = data?['accessToken'] as String?;
      final nextRefresh = data?['refreshToken'] as String?;

      if (body?['success'] == true &&
          nextAccess != null &&
          nextAccess.isNotEmpty &&
          nextRefresh != null &&
          nextRefresh.isNotEmpty) {
        await tokenStorage.saveTokens(
          accessToken: nextAccess,
          refreshToken: nextRefresh,
        );
        completer.complete(true);
        return true;
      }

      await tokenStorage.clearTokens();
      completer.complete(false);
      return false;
    } catch (_) {
      await tokenStorage.clearTokens();
      completer.complete(false);
      return false;
    } finally {
      _inFlight = null;
    }
  }
}

bool _isAuthPublicPath(String path) {
  return path.contains('/auth/login') ||
      path.contains('/auth/refresh') ||
      path.contains('/auth/register/student') ||
      path.contains('/auth/register/teacher') ||
      path.contains('/auth/student-lookup') ||
      path.contains('/auth/forgot-password') ||
      path.contains('/auth/reset-password') ||
      path.contains('/auth/verify-email') ||
      path.contains('/auth/resend-verification') ||
      path.contains('/auth/biometric/login');
}

/// Centralized API networking client combining:
/// - Smart DNS failover (`IOHttpClientAdapter` + `HttpClient.connectionFactory`)
/// - Safe retry & exponential backoff (`NetworkRetryInterceptor`)
/// - Single-flight JWT access/refresh token rotation
/// - API health probing
class NetworkClient {
  NetworkClient({
    required this.config,
    required this.failoverManager,
    required this.tokenStorage,
    HttpClientAdapter? customAdapter,
    Future<void> Function(Duration delay)? retrySleepFn,
  }) {
    dio = Dio(
      BaseOptions(
        baseUrl: config.apiBaseUrl,
        connectTimeout: config.connectTimeout,
        receiveTimeout: config.receiveTimeout,
        sendTimeout: config.sendTimeout,
        headers: const <String, dynamic>{'Accept': 'application/json'},
      ),
    );

    if (customAdapter != null) {
      dio.httpClientAdapter = customAdapter;
    } else {
      platformConfigureDioAdapter(dio, failoverManager, config);
    }

    final refreshCoordinator = _SingleFlightRefreshCoordinator();

    // 1. Auth token injection & single-flight 401 refresh.
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await tokenStorage.readAccessToken();
          if (token != null &&
              token.isNotEmpty &&
              !_isAuthPublicPath(options.path)) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final statusCode = error.response?.statusCode;
          final request = error.requestOptions;
          final alreadyRetried = request.extra['_saicRetried'] == true;

          if (statusCode == 401 &&
              !alreadyRetried &&
              !_isAuthPublicPath(request.path)) {
            final refreshed = await refreshCoordinator.refresh(
              dio,
              tokenStorage,
              failoverManager,
              config,
            );
            if (refreshed) {
              final newToken = await tokenStorage.readAccessToken();
              if (newToken != null && newToken.isNotEmpty) {
                request.extra['_saicRetried'] = true;
                request.headers['Authorization'] = 'Bearer $newToken';
                try {
                  final retryResponse = await dio.fetch<dynamic>(request);
                  handler.resolve(retryResponse);
                  return;
                } catch (retryError) {
                  if (retryError is DioException) {
                    handler.next(retryError);
                    return;
                  }
                }
              }
            }
          }
          handler.next(error);
        },
      ),
    );

    // 2. Smart DNS failover & safe transient retry with exponential backoff.
    dio.interceptors.add(
      NetworkRetryInterceptor(
        dio: dio,
        config: config,
        failoverManager: failoverManager,
        sleepFn: retrySleepFn,
      ),
    );
  }

  final NetworkConfig config;
  final DnsFailoverManager failoverManager;
  final SecureTokenStorage tokenStorage;
  late final Dio dio;

  Future<ApiHealthCheckResult> checkHealth() =>
      failoverManager.checkApiHealth(dio);
}

/// Creates a production [DnsFailoverManager] backed by the current platform's
/// OS DNS lookup, DoH client, and interface connectivity probe.
DnsFailoverManager createDefaultDnsFailoverManager(NetworkConfig config) {
  final cache = DnsCache();
  final healthMonitor = DnsHealthMonitor(
    failureThreshold: config.circuitBreakerFailureThreshold,
    cooldownDuration: config.circuitBreakerCooldown,
  );
  final resolver = SmartDnsResolver(
    config: config,
    cache: cache,
    healthMonitor: healthMonitor,
    systemLookup: platformSystemDnsLookup,
    dohQuery: (provider, host, recordType, timeout) =>
        platformPerformDohQuery(provider, host, recordType, timeout, config),
  );
  final connectivityMonitor = NetworkConnectivityMonitor(
    probeFn: platformProbeConnectivity,
  );

  return DnsFailoverManager(
    config: config,
    cache: cache,
    healthMonitor: healthMonitor,
    resolver: resolver,
    connectivityMonitor: connectivityMonitor,
  );
}

final networkConfigProvider = Provider<NetworkConfig>((ref) {
  return NetworkConfig.defaults();
});

final dnsFailoverManagerProvider = Provider<DnsFailoverManager>((ref) {
  final config = ref.watch(networkConfigProvider);
  final manager = createDefaultDnsFailoverManager(config);
  ref.onDispose(manager.dispose);
  return manager;
});

final networkClientProvider = Provider<NetworkClient>((ref) {
  final config = ref.watch(networkConfigProvider);
  final failoverManager = ref.watch(dnsFailoverManagerProvider);
  final tokenStorage = ref.watch(secureTokenStorageProvider);
  return NetworkClient(
    config: config,
    failoverManager: failoverManager,
    tokenStorage: tokenStorage,
  );
});
