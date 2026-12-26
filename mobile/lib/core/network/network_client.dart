import 'dart:async';

import 'package:dio/dio.dart';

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
    NetworkConfig config, {
    void Function()? onTerminalSessionExpired,
  }) async {
    final existing = _inFlight;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<bool>();
    _inFlight = completer;

    Dio? refreshDio;
    var ownsAdapter = false;
    try {
      final refreshToken = await tokenStorage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete(false);
        return false;
      }

      refreshDio = Dio(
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
      if (dio.httpClientAdapter.runtimeType.toString().contains(
            'IOHttpClientAdapter',
          ) ||
          dio.httpClientAdapter.runtimeType.toString().contains(
            'BrowserHttpClientAdapter',
          )) {
        platformConfigureDioAdapter(refreshDio, failoverManager, config);
        ownsAdapter = true;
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
      onTerminalSessionExpired?.call();
      completer.complete(false);
      return false;
    } on DioException catch (err) {
      final status = err.response?.statusCode;
      // Only wipe tokens on terminal auth rejection (401/403), NEVER on
      // transient offline / timeout errors.
      if (status == 401 || status == 403) {
        await tokenStorage.clearTokens();
        onTerminalSessionExpired?.call();
      }
      completer.complete(false);
      return false;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      if (ownsAdapter) {
        refreshDio?.close(force: false);
      }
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
              onTerminalSessionExpired: () {
                if (!_sessionExpiredController.isClosed) {
                  _sessionExpiredController.add(null);
                }
              },
            );
            if (refreshed) {
              // Finalized multipart FormData cannot be replayed safely.
              final data = request.data;
              if (data is FormData && data.isFinalized) {
                handler.next(error);
                return;
              }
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
  final StreamController<void> _sessionExpiredController =
      StreamController<void>.broadcast();

  /// Fires whenever token refresh fails with a terminal 401/403 so auth
  /// state transitions immediately to unauthenticated instead of staying stuck.
  Stream<void> get onSessionExpired => _sessionExpiredController.stream;

  void dispose() {
    _sessionExpiredController.close();
  }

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
