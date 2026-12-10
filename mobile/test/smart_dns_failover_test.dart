import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saic_campus/core/network/dio_client.dart';
import 'package:saic_campus/core/network/dns_cache.dart';
import 'package:saic_campus/core/network/dns_failover_manager.dart';
import 'package:saic_campus/core/network/dns_health_monitor.dart';
import 'package:saic_campus/core/network/network_client.dart';
import 'package:saic_campus/core/network/network_config.dart';
import 'package:saic_campus/core/network/network_connectivity_monitor.dart';
import 'package:saic_campus/core/network/network_exceptions.dart';
import 'package:saic_campus/core/network/network_retry_interceptor.dart';
import 'package:saic_campus/core/network/smart_dns_resolver.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';

class _InMemoryTokenStorage extends SecureTokenStorage {
  String? _access;
  String? _refresh;

  @override
  Future<String?> readAccessToken() async => _access;

  @override
  Future<String?> readRefreshToken() async => _refresh;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _access = accessToken;
    _refresh = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
  }
}

typedef _FetchHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final _FetchHandler _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(
  Map<String, dynamic> body, {
  int statusCode = 200,
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  const testHost = 'server.mytsbd.top';
  const validIpv4 = ResolvedIpAddress(address: '138.252.124.50', isIpv6: false);
  const validIpv6 = ResolvedIpAddress(
    address: '2606:4700:4700::64',
    isIpv6: true,
  );

  NetworkConfig makeConfig({int maxRetries = 2}) => NetworkConfig(
    apiBaseUrl: 'https://$testHost/api/v1',
    maxRetryAttempts: maxRetries,
    initialRetryBackoff: const Duration(milliseconds: 1),
    maxRetryBackoff: const Duration(milliseconds: 5),
    circuitBreakerFailureThreshold: 2,
    circuitBreakerCooldown: const Duration(seconds: 30),
    minCacheTtl: const Duration(seconds: 30),
    maxCacheTtl: const Duration(hours: 1),
    defaultCacheTtl: const Duration(minutes: 5),
  );

  group('SmartDnsResolver & Failover Scenarios', () {
    test('1. Normal ISP DNS resolves via Layer 1 and caches result', () async {
      var systemCalls = 0;
      var dohCalls = 0;
      final config = makeConfig();
      final cache = DnsCache();
      final health = DnsHealthMonitor(
        failureThreshold: config.circuitBreakerFailureThreshold,
        cooldownDuration: config.circuitBreakerCooldown,
      );
      final resolver = SmartDnsResolver(
        config: config,
        cache: cache,
        healthMonitor: health,
        systemLookup: (host, _) async {
          systemCalls++;
          return <ResolvedIpAddress>[validIpv4];
        },
        dohQuery: (_, _, _, _) async {
          dohCalls++;
          return const DohQueryResponse(
            addresses: <ResolvedIpAddress>[validIpv4],
            ttl: Duration(minutes: 5),
          );
        },
      );

      final first = await resolver.resolve(testHost);
      final second = await resolver.resolve(testHost);

      expect(first.source, DnsResolverType.system);
      expect(first.fromCache, isFalse);
      expect(first.addresses.first.address, '138.252.124.50');
      expect(second.fromCache, isTrue);
      expect(systemCalls, 1);
      expect(dohCalls, 0);
    });

    test('2. ISP DNS failure falls back automatically to Cloudflare DoH', () async {
      final config = makeConfig();
      final cache = DnsCache();
      final health = DnsHealthMonitor(
        failureThreshold: config.circuitBreakerFailureThreshold,
        cooldownDuration: config.circuitBreakerCooldown,
      );
      final resolver = SmartDnsResolver(
        config: config,
        cache: cache,
        healthMonitor: health,
        systemLookup: (_, _) async => throw Exception('Failed host lookup'),
        dohQuery: (provider, host, recordType, _) async {
          if (provider.type == DnsResolverType.cloudflareDoh &&
              recordType == 'A') {
            return const DohQueryResponse(
              addresses: <ResolvedIpAddress>[validIpv4],
              ttl: Duration(minutes: 3),
            );
          }
          return const DohQueryResponse(
            addresses: <ResolvedIpAddress>[],
            ttl: Duration(minutes: 3),
          );
        },
      );

      final result = await resolver.resolve(testHost);
      expect(result.source, DnsResolverType.cloudflareDoh);
      expect(result.addresses.first, validIpv4);
      expect(health.snapshot(DnsResolverType.system).totalFailures, 1);
      expect(health.snapshot(DnsResolverType.cloudflareDoh).totalSuccesses, 1);
    });

    test('3 & 4. Cloudflare DoH failure falls back to Google DoH and trips breaker', () async {
      final config = makeConfig();
      final cache = DnsCache();
      final health = DnsHealthMonitor(
        failureThreshold: 2,
        cooldownDuration: const Duration(seconds: 60),
      );
      final resolver = SmartDnsResolver(
        config: config,
        cache: cache,
        healthMonitor: health,
        systemLookup: (_, _) async => throw Exception('ISP DNS NXDOMAIN'),
        dohQuery: (provider, host, recordType, _) async {
          if (provider.type == DnsResolverType.cloudflareDoh) {
            throw Exception('Cloudflare timeout');
          }
          if (provider.type == DnsResolverType.googleDoh && recordType == 'A') {
            return const DohQueryResponse(
              addresses: <ResolvedIpAddress>[validIpv4],
              ttl: Duration(minutes: 4),
            );
          }
          return const DohQueryResponse(
            addresses: <ResolvedIpAddress>[],
            ttl: Duration(minutes: 4),
          );
        },
      );

      final res1 = await resolver.resolve(testHost, forceRefresh: true);
      final res2 = await resolver.resolve(testHost, forceRefresh: true);

      expect(res1.source, DnsResolverType.googleDoh);
      expect(res2.source, DnsResolverType.googleDoh);
      expect(health.stateOf(DnsResolverType.cloudflareDoh), CircuitState.open);
      expect(health.stateOf(DnsResolverType.googleDoh), CircuitState.closed);
    });

    test('5. Both DoH providers unavailable throws typed DnsResolutionException', () async {
      final config = makeConfig();
      final resolver = SmartDnsResolver(
        config: config,
        cache: DnsCache(),
        healthMonitor: DnsHealthMonitor(
          failureThreshold: 2,
          cooldownDuration: const Duration(seconds: 30),
        ),
        systemLookup: (_, _) async => throw Exception('System DNS down'),
        dohQuery: (_, _, _, _) async => throw Exception('DoH unreachable'),
      );

      await expectLater(
        () => resolver.resolve(testHost),
        throwsA(isA<DnsResolutionException>()),
      );
    });

    test('6, 7 & 8. Network switching, Wi-Fi disconnect, and Mobile data restore', () async {
      final config = makeConfig();
      final cache = DnsCache();
      final health = DnsHealthMonitor(
        failureThreshold: 1,
        cooldownDuration: const Duration(minutes: 5),
      );
      var useBrokenWifi = true;

      final resolver = SmartDnsResolver(
        config: config,
        cache: cache,
        healthMonitor: health,
        systemLookup: (_, _) async {
          if (useBrokenWifi) throw Exception('Wi-Fi ISP DNS broken');
          return <ResolvedIpAddress>[validIpv4];
        },
        dohQuery: (provider, _, recordType, _) async {
          if (recordType == 'A') {
            return const DohQueryResponse(
              addresses: <ResolvedIpAddress>[validIpv4],
              ttl: Duration(minutes: 5),
            );
          }
          return const DohQueryResponse(
            addresses: <ResolvedIpAddress>[],
            ttl: Duration(minutes: 5),
          );
        },
      );

      var currentSnapshot = NetworkConnectivitySnapshot(
        transport: NetworkTransportType.wifi,
        interfaceSignature: 'wlan0:192.168.1.5',
        observedAtUtc: DateTime.now().toUtc(),
      );
      final connectivity = NetworkConnectivityMonitor(
        probeFn: () async => currentSnapshot,
      );
      final manager = DnsFailoverManager(
        config: config,
        cache: cache,
        healthMonitor: health,
        resolver: resolver,
        connectivityMonitor: connectivity,
      );
      addTearDown(manager.dispose);

      // On broken Wi-Fi: falls back to Cloudflare DoH & opens System breaker.
      final onWifi = await manager.resolveHost(testHost);
      expect(onWifi.source, DnsResolverType.cloudflareDoh);
      expect(health.stateOf(DnsResolverType.system), CircuitState.open);
      expect(cache.length, 1);

      // 7. Wi-Fi disconnects -> offline.
      currentSnapshot = NetworkConnectivitySnapshot(
        transport: NetworkTransportType.offline,
        interfaceSignature: 'offline',
        observedAtUtc: DateTime.now().toUtc(),
      );
      connectivity.reportState(currentSnapshot);
      await Future<void>.delayed(Duration.zero);
      expect(await manager.recoverFromDnsFailure(testHost), isNull);

      // 6 & 8. Switch to Mobile Data -> cache cleared, breaker reset, System DNS recovers.
      useBrokenWifi = false;
      currentSnapshot = NetworkConnectivitySnapshot(
        transport: NetworkTransportType.mobile,
        interfaceSignature: 'rmnet0:10.55.12.9',
        observedAtUtc: DateTime.now().toUtc(),
      );
      connectivity.reportState(currentSnapshot);
      await Future<void>.delayed(Duration.zero);

      expect(cache.length, 0);
      expect(health.stateOf(DnsResolverType.system), CircuitState.closed);

      final onMobile = await manager.resolveHost(testHost);
      expect(onMobile.source, DnsResolverType.system);
    });

    test('9. IPv4-only network resolves A records and rejects private/bogon IPs', () {
      final payload = jsonEncode(<String, dynamic>{
        'Status': 0,
        'Answer': <Map<String, dynamic>>[
          <String, dynamic>{'type': 1, 'TTL': 120, 'data': '127.0.0.1'},
          <String, dynamic>{'type': 1, 'TTL': 120, 'data': '192.168.1.1'},
          <String, dynamic>{'type': 1, 'TTL': 120, 'data': '138.252.124.50'},
        ],
      });

      final parsed = DnsResponseValidator.parseDohJsonPayload(
        host: testHost,
        body: payload,
        expectedRecordType: 'A',
        config: makeConfig(),
      );

      expect(parsed.addresses, <ResolvedIpAddress>[validIpv4]);
      expect(parsed.ttl, const Duration(seconds: 120));
    });

    test('10. IPv6 network resolves AAAA records and rejects ::1 / fe80::', () async {
      final config = makeConfig();
      final resolver = SmartDnsResolver(
        config: config,
        cache: DnsCache(),
        healthMonitor: DnsHealthMonitor(
          failureThreshold: 2,
          cooldownDuration: const Duration(seconds: 30),
        ),
        systemLookup: (_, _) async => throw Exception('No IPv4 system DNS'),
        dohQuery: (_, _, recordType, _) async {
          if (recordType == 'AAAA') {
            return const DohQueryResponse(
              addresses: <ResolvedIpAddress>[
                ResolvedIpAddress(address: '::1', isIpv6: true),
                ResolvedIpAddress(address: 'fe80::1', isIpv6: true),
                validIpv6,
              ],
              ttl: Duration(minutes: 2),
            );
          }
          return const DohQueryResponse(
            addresses: <ResolvedIpAddress>[],
            ttl: Duration(minutes: 2),
          );
        },
      );

      final res = await resolver.resolve(testHost);
      expect(res.addresses, <ResolvedIpAddress>[validIpv6]);
      expect(res.addresses.first.isIpv6, isTrue);
    });

    test('11. Expired DNS cache triggers fresh resolution after TTL', () async {
      var now = DateTime.utc(2026, 12, 3, 12, 0, 0);
      var lookups = 0;
      final config = makeConfig();
      final cache = DnsCache(clock: () => now);
      final resolver = SmartDnsResolver(
        config: config,
        cache: cache,
        healthMonitor: DnsHealthMonitor(
          failureThreshold: 2,
          cooldownDuration: const Duration(seconds: 30),
          clock: () => now,
        ),
        clock: () => now,
        systemLookup: (_, _) async {
          lookups++;
          return <ResolvedIpAddress>[validIpv4];
        },
        dohQuery: (_, _, _, _) async => const DohQueryResponse(
          addresses: <ResolvedIpAddress>[],
          ttl: Duration(seconds: 60),
        ),
      );

      final first = await resolver.resolve(testHost);
      expect(first.fromCache, isFalse);
      expect(lookups, 1);

      now = now.add(const Duration(minutes: 6));
      final afterExpiry = await resolver.resolve(testHost);
      expect(afterExpiry.fromCache, isFalse);
      expect(lookups, 2);
    });
  });

  group('NetworkClient, Retry Interceptor, Security & Auth Scenarios', () {
    DnsFailoverManager makeOnlineManager(NetworkConfig config) {
      final cache = DnsCache();
      final health = DnsHealthMonitor(
        failureThreshold: config.circuitBreakerFailureThreshold,
        cooldownDuration: config.circuitBreakerCooldown,
      );
      final resolver = SmartDnsResolver(
        config: config,
        cache: cache,
        healthMonitor: health,
        systemLookup: (_, _) async => <ResolvedIpAddress>[validIpv4],
        dohQuery: (_, _, _, _) async => const DohQueryResponse(
          addresses: <ResolvedIpAddress>[validIpv4],
          ttl: Duration(minutes: 5),
        ),
      );
      final connectivity = NetworkConnectivityMonitor(
        probeFn: () async => NetworkConnectivitySnapshot(
          transport: NetworkTransportType.wifi,
          interfaceSignature: 'wlan0:192.168.0.2',
          observedAtUtc: DateTime.now().toUtc(),
        ),
      );
      return DnsFailoverManager(
        config: config,
        cache: cache,
        healthMonitor: health,
        resolver: resolver,
        connectivityMonitor: connectivity,
      );
    }

    test('12. Invalid SSL certificate is NEVER retried and surfaces BAD_CERTIFICATE', () async {
      final config = makeConfig(maxRetries: 3);
      final manager = makeOnlineManager(config);
      addTearDown(manager.dispose);

      var attempts = 0;
      final client = NetworkClient(
        config: config,
        failoverManager: manager,
        tokenStorage: _InMemoryTokenStorage(),
        retrySleepFn: (_) async {},
        customAdapter: _FakeHttpClientAdapter((options) async {
          attempts++;
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.badCertificate,
            message: 'CERTIFICATE_VERIFY_FAILED',
          );
        }),
      );

      DioException? caught;
      try {
        await client.dio.get<Map<String, dynamic>>('/health');
      } on DioException catch (e) {
        caught = e;
      }

      expect(attempts, 1);
      expect(caught, isNotNull);
      expect(classifyDioException(caught!).code, 'BAD_CERTIFICATE');
    });

    test('13. API timeout retries safe GET with backoff and recovers', () async {
      final config = makeConfig(maxRetries: 2);
      final manager = makeOnlineManager(config);
      addTearDown(manager.dispose);

      var attempts = 0;
      final delays = <Duration>[];
      final client = NetworkClient(
        config: config,
        failoverManager: manager,
        tokenStorage: _InMemoryTokenStorage(),
        retrySleepFn: (d) async => delays.add(d),
        customAdapter: _FakeHttpClientAdapter((options) async {
          attempts++;
          if (attempts == 1) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionTimeout,
            );
          }
          return _jsonResponse(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{'status': 'ok'},
          });
        }),
      );

      final res = await client.dio.get<Map<String, dynamic>>('/notices');
      expect(res.statusCode, 200);
      expect(attempts, 2);
      expect(delays.length, 1);
    });

    test('14. Backend unavailable (503) retries safe GET then surfaces error', () async {
      final config = makeConfig(maxRetries: 2);
      final manager = makeOnlineManager(config);
      addTearDown(manager.dispose);

      var attempts = 0;
      final client = NetworkClient(
        config: config,
        failoverManager: manager,
        tokenStorage: _InMemoryTokenStorage(),
        retrySleepFn: (_) async {},
        customAdapter: _FakeHttpClientAdapter((options) async {
          attempts++;
          return _jsonResponse(
            <String, dynamic>{
              'success': false,
              'error': <String, dynamic>{
                'code': 'SERVICE_UNAVAILABLE',
                'message': 'Backend unavailable',
              },
            },
            statusCode: 503,
          );
        }),
      );

      await expectLater(
        () => client.dio.get<Map<String, dynamic>>('/academics/catalog'),
        throwsA(isA<DioException>()),
      );
      expect(attempts, 3); // 1 initial + 2 retries
    });

    test('15. Authentication token refresh rotates tokens and retries original request', () async {
      final config = makeConfig(maxRetries: 1);
      final manager = makeOnlineManager(config);
      addTearDown(manager.dispose);

      final storage = _InMemoryTokenStorage();
      await storage.saveTokens(
        accessToken: 'expired-access',
        refreshToken: 'valid-refresh',
      );

      var meCalls = 0;
      var refreshCalls = 0;
      final client = NetworkClient(
        config: config,
        failoverManager: manager,
        tokenStorage: storage,
        retrySleepFn: (_) async {},
        customAdapter: _FakeHttpClientAdapter((options) async {
          if (options.path.contains('/auth/refresh')) {
            refreshCalls++;
            return _jsonResponse(<String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'accessToken': 'fresh-access',
                'refreshToken': 'fresh-refresh',
              },
            });
          }
          meCalls++;
          if (options.headers['Authorization'] == 'Bearer expired-access') {
            return _jsonResponse(
              <String, dynamic>{
                'success': false,
                'error': <String, dynamic>{
                  'code': 'UNAUTHORIZED',
                  'message': 'Token expired',
                },
              },
              statusCode: 401,
            );
          }
          expect(options.headers['Authorization'], 'Bearer fresh-access');
          return _jsonResponse(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{'id': 'user-1'},
          });
        }),
      );

      final res = await client.dio.get<Map<String, dynamic>>('/auth/me');
      expect(res.statusCode, 200);
      expect(refreshCalls, 1);
      expect(meCalls, 2);
      expect(await storage.readAccessToken(), 'fresh-access');
    });

    test('16. Duplicate request prevention: POST gets Idempotency-Key and does NOT retry receiveTimeout', () async {
      final config = makeConfig(maxRetries: 3);
      final manager = makeOnlineManager(config);
      addTearDown(manager.dispose);

      var attempts = 0;
      String? capturedKey;
      final client = NetworkClient(
        config: config,
        failoverManager: manager,
        tokenStorage: _InMemoryTokenStorage(),
        retrySleepFn: (_) async {},
        customAdapter: _FakeHttpClientAdapter((options) async {
          attempts++;
          capturedKey = options.headers[NetworkRetryInterceptor.idempotencyHeader]
              as String?;
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          );
        }),
      );

      await expectLater(
        () => client.dio.post<Map<String, dynamic>>(
          '/assignments/1/submit',
          data: <String, dynamic>{'text': 'Submission'},
        ),
        throwsA(isA<DioException>()),
      );

      // Must NOT retry receiveTimeout on POST so duplicate writes cannot occur.
      expect(attempts, 1);
      expect(capturedKey, isNotNull);
      expect(capturedKey, startsWith('saic-'));
    });
  });
}
