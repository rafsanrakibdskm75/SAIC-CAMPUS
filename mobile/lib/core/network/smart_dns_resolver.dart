import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'dns_cache.dart';
import 'dns_health_monitor.dart';
import 'network_config.dart';
import 'network_exceptions.dart';

/// Raw response returned by a DoH JSON query (RFC 8484 / DNS-JSON).
class DohQueryResponse {
  const DohQueryResponse({
    required this.addresses,
    required this.ttl,
  });

  final List<ResolvedIpAddress> addresses;
  final Duration ttl;
}

/// Output of a successful [SmartDnsResolver.resolve] call.
class DnsResolutionResult {
  const DnsResolutionResult({
    required this.host,
    required this.addresses,
    required this.source,
    required this.fromCache,
    required this.ttl,
  });

  final String host;
  final List<ResolvedIpAddress> addresses;
  final DnsResolverType source;
  final bool fromCache;
  final Duration ttl;
}

typedef SystemDnsLookupFn = Future<List<ResolvedIpAddress>> Function(
  String host,
  Duration timeout,
);

typedef DohQueryFn = Future<DohQueryResponse> Function(
  DohProviderConfig provider,
  String host,
  String recordType,
  Duration timeout,
);

/// Validates and parses DNS answers to guard against malformed records,
/// bogon/private IP injection (DNS cache poisoning), and invalid TTLs.
abstract final class DnsResponseValidator {
  static List<ResolvedIpAddress> validateAddresses(
    String host,
    Iterable<ResolvedIpAddress> candidates,
  ) {
    final allowPrivate = _isLocalDevHost(host);
    final seen = <String>{};
    final ipv4 = <ResolvedIpAddress>[];
    final ipv6 = <ResolvedIpAddress>[];

    for (final candidate in candidates) {
      final ip = candidate.address.trim();
      if (ip.isEmpty || seen.contains(ip)) continue;

      if (candidate.isIpv6) {
        if (!_isValidIpv6(ip)) continue;
        if (!allowPrivate && _isDisallowedPublicIpv6(ip)) continue;
        seen.add(ip);
        ipv6.add(ResolvedIpAddress(address: ip, isIpv6: true));
      } else {
        final octets = _parseIpv4(ip);
        if (octets == null) continue;
        if (!allowPrivate && _isDisallowedPublicIpv4(octets)) continue;
        seen.add(ip);
        ipv4.add(ResolvedIpAddress(address: ip, isIpv6: false));
      }
    }

    // Prefer IPv4 first when both families exist for broad compatibility on
    // IPv4-only ISPs while retaining all IPv6 AAAA records for IPv6 networks.
    return <ResolvedIpAddress>[...ipv4, ...ipv6];
  }

  /// Parses a Cloudflare/Google DNS-JSON payload (`Status`, `Answer`).
  static DohQueryResponse parseDohJsonPayload({
    required String host,
    required String body,
    required String expectedRecordType,
    required NetworkConfig config,
  }) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw DnsResolutionException(
        host: host,
        message: 'Malformed DoH JSON payload.',
      );
    }

    final status = decoded['Status'];
    if (status != 0) {
      throw DnsResolutionException(
        host: host,
        message: 'DoH resolver returned DNS status $status.',
      );
    }

    final answers = decoded['Answer'];
    if (answers is! List) {
      return DohQueryResponse(
        addresses: const <ResolvedIpAddress>[],
        ttl: config.defaultCacheTtl,
      );
    }

    final expectedCode = expectedRecordType == 'AAAA' ? 28 : 1;
    final rawAddresses = <ResolvedIpAddress>[];
    int? minTtlSeconds;

    for (final item in answers) {
      if (item is! Map<String, dynamic>) continue;
      final type = item['type'];
      final data = item['data'];
      if (type != expectedCode || data is! String) continue;

      rawAddresses.add(
        ResolvedIpAddress(
          address: data.trim(),
          isIpv6: expectedCode == 28,
        ),
      );

      final ttlVal = item['TTL'];
      if (ttlVal is int && ttlVal > 0) {
        if (minTtlSeconds == null || ttlVal < minTtlSeconds) {
          minTtlSeconds = ttlVal;
        }
      }
    }

    final validated = validateAddresses(host, rawAddresses);
    final ttl = config.clampTtl(
      minTtlSeconds != null
          ? Duration(seconds: minTtlSeconds)
          : config.defaultCacheTtl,
    );

    return DohQueryResponse(addresses: validated, ttl: ttl);
  }

  static bool isIpLiteral(String host) {
    final trimmed = host.trim();
    return _parseIpv4(trimmed) != null || _isValidIpv6(trimmed);
  }

  static bool _isLocalDevHost(String host) {
    final lower = host.trim().toLowerCase();
    return lower == 'localhost' ||
        lower.endsWith('.local') ||
        lower.endsWith('.localhost') ||
        lower == '10.0.2.2' ||
        lower == '127.0.0.1';
  }

  static List<int>? _parseIpv4(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    final octets = <int>[];
    for (final part in parts) {
      if (part.isEmpty || part.length > 3) return null;
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) return null;
      octets.add(value);
    }
    return octets;
  }

  static bool _isDisallowedPublicIpv4(List<int> o) {
    final a = o[0];
    final b = o[1];
    if (a == 0 || a == 127) return true; // Unspecified / Loopback
    if (a == 10) return true; // RFC1918
    if (a == 172 && b >= 16 && b <= 31) return true; // RFC1918
    if (a == 192 && b == 168) return true; // RFC1918
    if (a == 169 && b == 254) return true; // Link-local
    if (a >= 224) return true; // Multicast / Reserved
    return false;
  }

  static bool _isValidIpv6(String ip) {
    if (!ip.contains(':')) return false;
    try {
      Uri.parseIPv6Address(ip);
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _isDisallowedPublicIpv6(String ip) {
    final bytes = Uri.parseIPv6Address(ip);
    if (bytes.length != 16) return true;

    // Unspecified ::
    final allZero = bytes.every((b) => b == 0);
    if (allZero) return true;

    // Loopback ::1
    var isLoopback = true;
    for (var i = 0; i < 15; i++) {
      if (bytes[i] != 0) {
        isLoopback = false;
        break;
      }
    }
    if (isLoopback && bytes[15] == 1) return true;

    final first = bytes[0];
    final second = bytes[1];
    // Unique local fc00::/7
    if ((first & 0xfe) == 0xfc) return true;
    // Link-local fe80::/10
    if (first == 0xfe && (second & 0xc0) == 0x80) return true;
    // Multicast ff00::/8
    if (first == 0xff) return true;

    return false;
  }
}

/// Multi-layer Smart DNS resolver implementing:
/// - Cache lookup (TTL-aware)
/// - Layer 1: System DNS
/// - Layer 2: Cloudflare DoH (with secure anycast bootstrap)
/// - Layer 3: Google DoH (with secure anycast bootstrap)
/// - Circuit-breaker skipping and single-flight request deduplication
class SmartDnsResolver {
  SmartDnsResolver({
    required this.config,
    required this.cache,
    required this.healthMonitor,
    required this.systemLookup,
    required this.dohQuery,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final NetworkConfig config;
  final DnsCache cache;
  final DnsHealthMonitor healthMonitor;
  final SystemDnsLookupFn systemLookup;
  final DohQueryFn dohQuery;
  final DateTime Function() _clock;

  final Map<String, Future<DnsResolutionResult>> _inFlight =
      <String, Future<DnsResolutionResult>>{};

  Future<DnsResolutionResult> resolve(
    String host, {
    bool forceRefresh = false,
  }) {
    final normalized = host.trim().toLowerCase();
    if (normalized.isEmpty) {
      return Future<DnsResolutionResult>.error(
        const DnsResolutionException(
          host: '',
          message: 'Cannot resolve an empty hostname.',
        ),
      );
    }

    if (DnsResponseValidator.isIpLiteral(normalized)) {
      final isV6 = normalized.contains(':');
      return Future<DnsResolutionResult>.value(
        DnsResolutionResult(
          host: normalized,
          addresses: <ResolvedIpAddress>[
            ResolvedIpAddress(address: normalized, isIpv6: isV6),
          ],
          source: DnsResolverType.system,
          fromCache: false,
          ttl: config.maxCacheTtl,
        ),
      );
    }

    if (!forceRefresh) {
      final cached = cache.getValid(normalized);
      if (cached != null) {
        return Future<DnsResolutionResult>.value(
          DnsResolutionResult(
            host: normalized,
            addresses: cached.addresses,
            source: cached.source,
            fromCache: true,
            ttl: cached.remainingTtl(_clock()),
          ),
        );
      }
    }

    final existing = _inFlight[normalized];
    if (existing != null && !forceRefresh) {
      return existing;
    }

    final future = _resolveLayered(normalized);
    _inFlight[normalized] = future;
    return future.then(
      (value) {
        if (identical(_inFlight[normalized], future)) {
          _inFlight.remove(normalized);
        }
        return value;
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_inFlight[normalized], future)) {
          _inFlight.remove(normalized);
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
  }

  Future<DnsResolutionResult> _resolveLayered(String host) async {
    final errors = <String>[];

    // Layer 1: System DNS (skipped only while its circuit breaker is open).
    if (healthMonitor.isAvailable(DnsResolverType.system)) {
      try {
        final raw = await systemLookup(host, config.systemDnsTimeout);
        final valid = DnsResponseValidator.validateAddresses(host, raw);
        if (valid.isNotEmpty) {
          healthMonitor.recordSuccess(DnsResolverType.system);
          cache.put(
            host: host,
            addresses: valid,
            source: DnsResolverType.system,
            ttl: config.defaultCacheTtl,
          );
          _log('Resolved $host via System DNS (${valid.length} IP(s))');
          return DnsResolutionResult(
            host: host,
            addresses: valid,
            source: DnsResolverType.system,
            fromCache: false,
            ttl: config.defaultCacheTtl,
          );
        }
        healthMonitor.recordFailure(DnsResolverType.system);
        errors.add('System DNS returned no valid addresses');
      } catch (e) {
        healthMonitor.recordFailure(DnsResolverType.system);
        errors.add('System DNS failed');
        _log('System DNS lookup failed for $host');
      }
    }

    // Layer 2: Primary DoH (Cloudflare)
    final primary = await _tryDohProvider(config.primaryDoh, host, errors);
    if (primary != null) return primary;

    // Layer 3: Secondary DoH (Google)
    final secondary = await _tryDohProvider(config.secondaryDoh, host, errors);
    if (secondary != null) return secondary;

    // Last-resort probe: if System DNS was skipped because its circuit was open,
    // allow one direct attempt before failing completely.
    if (!healthMonitor.isAvailable(DnsResolverType.system)) {
      try {
        final raw = await systemLookup(host, config.systemDnsTimeout);
        final valid = DnsResponseValidator.validateAddresses(host, raw);
        if (valid.isNotEmpty) {
          healthMonitor.recordSuccess(DnsResolverType.system);
          cache.put(
            host: host,
            addresses: valid,
            source: DnsResolverType.system,
            ttl: config.defaultCacheTtl,
          );
          return DnsResolutionResult(
            host: host,
            addresses: valid,
            source: DnsResolverType.system,
            fromCache: false,
            ttl: config.defaultCacheTtl,
          );
        }
      } catch (_) {
        // Fall through to structured DnsResolutionException.
      }
    }

    throw DnsResolutionException(
      host: host,
      message:
          'Unable to resolve server address ($host). Please check your internet connection.',
      cause: errors.join('; '),
    );
  }

  Future<DnsResolutionResult?> _tryDohProvider(
    DohProviderConfig provider,
    String host,
    List<String> errors,
  ) async {
    if (!healthMonitor.isAvailable(provider.type)) {
      errors.add('${provider.name} circuit open');
      return null;
    }

    try {
      // Query A (IPv4) and AAAA (IPv6) concurrently so both IPv4-only and
      // IPv6-only networks are supported with minimal latency.
      final results = await Future.wait<DohQueryResponse?>(<Future<DohQueryResponse?>>[
        dohQuery(provider, host, 'A', config.dohTimeout)
            .then<DohQueryResponse?>((v) => v)
            .catchError((Object _) => null),
        dohQuery(provider, host, 'AAAA', config.dohTimeout)
            .then<DohQueryResponse?>((v) => v)
            .catchError((Object _) => null),
      ]);

      final combined = <ResolvedIpAddress>[];
      Duration? shortestTtl;

      for (final res in results) {
        if (res == null) continue;
        combined.addAll(res.addresses);
        if (res.addresses.isNotEmpty) {
          if (shortestTtl == null || res.ttl < shortestTtl) {
            shortestTtl = res.ttl;
          }
        }
      }

      final valid = DnsResponseValidator.validateAddresses(host, combined);
      if (valid.isEmpty) {
        healthMonitor.recordFailure(provider.type);
        errors.add('${provider.name} returned no valid records');
        return null;
      }

      final ttl = config.clampTtl(shortestTtl ?? config.defaultCacheTtl);
      healthMonitor.recordSuccess(provider.type);
      cache.put(
        host: host,
        addresses: valid,
        source: provider.type,
        ttl: ttl,
      );
      _log('Resolved $host via ${provider.name} (${valid.length} IP(s), TTL=${ttl.inSeconds}s)');

      return DnsResolutionResult(
        host: host,
        addresses: valid,
        source: provider.type,
        fromCache: false,
        ttl: ttl,
      );
    } catch (_) {
      healthMonitor.recordFailure(provider.type);
      errors.add('${provider.name} failed');
      _log('${provider.name} lookup failed for $host');
      return null;
    }
  }

  void _log(String message) {
    if (config.enableDiagnosticsLogging && kDebugMode) {
      debugPrint('[SmartDnsResolver] $message');
    }
  }
}
