import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'dns_cache.dart';
import 'dns_health_monitor.dart';
import 'network_config.dart';
import 'network_connectivity_monitor.dart';
import 'smart_dns_resolver.dart';

class ApiHealthCheckResult {
  const ApiHealthCheckResult({
    required this.healthy,
    required this.statusCode,
    required this.latencyMs,
    this.activeResolver,
    this.errorCode,
  });

  final bool healthy;
  final int? statusCode;
  final int latencyMs;
  final DnsResolverType? activeResolver;
  final String? errorCode;
}

/// Orchestrates DNS resolution, cache invalidation on network transitions,
/// resolver circuit-breaker recovery, and API health probes.
class DnsFailoverManager {
  DnsFailoverManager({
    required this.config,
    required this.cache,
    required this.healthMonitor,
    required this.resolver,
    required this.connectivityMonitor,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc()) {
    _connectivitySub = connectivityMonitor.onConnectivityChanged.listen(
      _handleNetworkChange,
    );
  }

  final NetworkConfig config;
  final DnsCache cache;
  final DnsHealthMonitor healthMonitor;
  final SmartDnsResolver resolver;
  final NetworkConnectivityMonitor connectivityMonitor;
  final DateTime Function() _clock;

  StreamSubscription<NetworkConnectivitySnapshot>? _connectivitySub;
  DateTime? _lastSystemRecoveryAttemptUtc;
  DnsResolverType _lastActiveResolver = DnsResolverType.system;

  DnsResolverType get lastActiveResolver => _lastActiveResolver;

  /// Resolves [host] through the layered Smart DNS stack, automatically
  /// attempting periodic recovery back to System DNS when DoH is active.
  Future<DnsResolutionResult> resolveHost(
    String host, {
    bool forceRefresh = false,
  }) async {
    _maybeAttemptSystemDnsRecovery();
    final result = await resolver.resolve(host, forceRefresh: forceRefresh);
    _lastActiveResolver = result.source;
    return result;
  }

  /// Called when an API request fails with a DNS or connection error.
  /// Checks connectivity, invalidates stale DNS entries for [host], and
  /// forces a fresh resolution via the failover stack.
  Future<DnsResolutionResult?> recoverFromDnsFailure(String host) async {
    final connectivity = await connectivityMonitor.refresh();
    if (!connectivity.isOnline) {
      return null;
    }

    cache.invalidateHost(host);
    // Mark the previously used resolver as failed if it was System DNS and
    // we haven't already opened its circuit breaker.
    if (_lastActiveResolver == DnsResolverType.system) {
      healthMonitor.recordFailure(DnsResolverType.system);
    }

    final result = await resolver.resolve(host, forceRefresh: true);
    _lastActiveResolver = result.source;
    return result;
  }

  /// Probes `/health` using the provided [dio] client (which already has the
  /// Smart DNS adapter attached).
  Future<ApiHealthCheckResult> checkApiHealth(Dio dio) async {
    final sw = Stopwatch()..start();
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/health',
        options: Options(
          sendTimeout: config.connectTimeout,
          receiveTimeout: config.connectTimeout,
          extra: const <String, dynamic>{'_saicHealthCheck': true},
        ),
      );
      sw.stop();
      final isOk = res.statusCode == 200 && res.data?['success'] == true;
      return ApiHealthCheckResult(
        healthy: isOk,
        statusCode: res.statusCode,
        latencyMs: sw.elapsedMilliseconds,
        activeResolver: _lastActiveResolver,
        errorCode: isOk ? null : 'UNHEALTHY_RESPONSE',
      );
    } on DioException catch (e) {
      sw.stop();
      return ApiHealthCheckResult(
        healthy: false,
        statusCode: e.response?.statusCode,
        latencyMs: sw.elapsedMilliseconds,
        activeResolver: _lastActiveResolver,
        errorCode: e.type.name,
      );
    } catch (_) {
      sw.stop();
      return ApiHealthCheckResult(
        healthy: false,
        statusCode: null,
        latencyMs: sw.elapsedMilliseconds,
        activeResolver: _lastActiveResolver,
        errorCode: 'UNKNOWN_ERROR',
      );
    }
  }

  void _handleNetworkChange(NetworkConnectivitySnapshot snapshot) {
    // Switching between Wi-Fi, mobile data, or reconnecting invalidates
    // previous ISP DNS results and resets circuit breakers so the new
    // network's System DNS gets a clean chance first.
    cache.clear();
    healthMonitor.resetAll();
    _lastActiveResolver = DnsResolverType.system;
    if (config.enableDiagnosticsLogging && kDebugMode) {
      debugPrint(
        '[DnsFailoverManager] Network changed -> ${snapshot.transport.name}; cleared DNS cache & reset breakers',
      );
    }
  }

  void _maybeAttemptSystemDnsRecovery() {
    if (_lastActiveResolver == DnsResolverType.system) return;
    final now = _clock();
    final lastAttempt = _lastSystemRecoveryAttemptUtc;
    if (lastAttempt != null &&
        now.difference(lastAttempt) < config.systemDnsRecoveryInterval) {
      return;
    }
    _lastSystemRecoveryAttemptUtc = now;
    healthMonitor.resetResolver(DnsResolverType.system);
  }

  void dispose() {
    _connectivitySub?.cancel();
    connectivityMonitor.dispose();
  }
}
