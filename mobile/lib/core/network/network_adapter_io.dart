import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'dns_cache.dart';
import 'dns_failover_manager.dart';
import 'network_config.dart';
import 'network_connectivity_monitor.dart';
import 'network_exceptions.dart';
import 'smart_dns_resolver.dart';

/// Layer 1: Standard OS DNS lookup using `dart:io` `InternetAddress.lookup`.
Future<List<ResolvedIpAddress>> platformSystemDnsLookup(
  String host,
  Duration timeout,
) async {
  final addresses = await InternetAddress.lookup(host).timeout(timeout);
  return addresses
      .map(
        (addr) => ResolvedIpAddress(
          address: addr.address,
          isIpv6: addr.type == InternetAddressType.IPv6,
        ),
      )
      .toList(growable: false);
}

/// Opens a TCP or TLS connection appropriate for [uri.scheme].
///
/// When [hostOrAddress] is a DoH-resolved [InternetAddress] on `https://`,
/// opens a raw TCP socket to the resolved IP and upgrades via
/// [SecureSocket.secure] with `host: uri.host` so TLS SNI and strict X.509
/// hostname verification succeed against the real domain instead of the IP.
Future<ConnectionTask<Socket>> _connectWithOptionalTls(
  dynamic hostOrAddress,
  int port,
  Uri uri,
) async {
  if (uri.scheme.toLowerCase() == 'https') {
    if (hostOrAddress is InternetAddress) {
      final rawTask = await Socket.startConnect(hostOrAddress, port);
      final secured = rawTask.socket.then(
        (socket) => SecureSocket.secure(socket, host: uri.host),
      );
      return ConnectionTask.fromSocket<Socket>(secured, rawTask.cancel);
    }
    return SecureSocket.startConnect(hostOrAddress, port);
  }
  return Socket.startConnect(hostOrAddress, port);
}

/// Layer 2 / 3: Performs a DNS-over-HTTPS (DNS-JSON) query on an isolated
/// `HttpClient` with:
/// - Zero auth tokens or cookies sent to the DoH provider.
/// - Strict TLS certificate and hostname verification (no `badCertificateCallback`).
/// - Secure anycast bootstrap fallback if the ISP blocks system DNS for
///   `cloudflare-dns.com` or `dns.google`, while preserving TLS SNI.
Future<DohQueryResponse> platformPerformDohQuery(
  DohProviderConfig provider,
  String host,
  String recordType,
  Duration timeout,
  NetworkConfig config,
) async {
  final client = HttpClient()..connectionTimeout = timeout;
  // Security: NEVER set badCertificateCallback. TLS verification stays strict.

  client.connectionFactory = (Uri uri, String? proxyHost, int? proxyPort) async {
    if (proxyHost != null && proxyHost.isNotEmpty) {
      return Socket.startConnect(proxyHost, proxyPort ?? 80);
    }

    final port = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);

    // Try system DNS for the DoH host first; if the ISP DNS is broken,
    // securely bootstrap to the provider's official anycast IP while
    // SecureSocket.secure verifies TLS SNI & X.509 certificate against `uri.host`.
    try {
      final sysAddrs = await InternetAddress.lookup(uri.host).timeout(
        const Duration(seconds: 2),
      );
      if (sysAddrs.isNotEmpty) {
        return await _connectWithOptionalTls(uri.host, port, uri);
      }
    } catch (_) {
      // Fall through to official anycast bootstrap addresses.
    }

    Object? lastError;
    for (final bootstrapIp in provider.bootstrapAddresses) {
      try {
        final addr = InternetAddress(bootstrapIp);
        return await _connectWithOptionalTls(addr, port, uri);
      } catch (e) {
        lastError = e;
      }
    }

    throw DnsResolutionException(
      host: uri.host,
      message: 'Unable to reach ${provider.name} bootstrap endpoints.',
      cause: lastError,
    );
  };

  try {
    final queryUri = provider.endpoint.replace(
      queryParameters: <String, String>{
        'name': host,
        'type': recordType,
      },
    );

    final request = await client.getUrl(queryUri).timeout(timeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/dns-json');
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');

    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw DnsResolutionException(
        host: host,
        message: '${provider.name} returned HTTP ${response.statusCode}.',
      );
    }

    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    return DnsResponseValidator.parseDohJsonPayload(
      host: host,
      body: body,
      expectedRecordType: recordType,
      config: config,
    );
  } finally {
    client.close(force: true);
  }
}

/// Inspects active OS network interfaces without background polling.
Future<NetworkConnectivitySnapshot> platformProbeConnectivity() async {
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: false,
    );
    if (interfaces.isEmpty) {
      return NetworkConnectivitySnapshot(
        transport: NetworkTransportType.offline,
        interfaceSignature: 'offline',
        observedAtUtc: DateTime.now().toUtc(),
      );
    }

    NetworkTransportType detected = NetworkTransportType.unknown;
    final parts = <String>[];

    for (final iface in interfaces) {
      final lower = iface.name.toLowerCase();
      if (lower.contains('wlan') ||
          lower.contains('wi-fi') ||
          lower.contains('wifi') ||
          lower == 'en0') {
        detected = NetworkTransportType.wifi;
      } else if (detected == NetworkTransportType.unknown &&
          (lower.contains('rmnet') ||
              lower.contains('ccmni') ||
              lower.contains('pdp_ip') ||
              lower.contains('cellular') ||
              lower.contains('wwan'))) {
        detected = NetworkTransportType.mobile;
      } else if (detected == NetworkTransportType.unknown &&
          (lower.contains('eth') || lower.contains('ethernet'))) {
        detected = NetworkTransportType.ethernet;
      }

      final addrs = iface.addresses.map((a) => a.address).toList()..sort();
      parts.add('${iface.name}:${addrs.join(",")}');
    }
    parts.sort();

    return NetworkConnectivitySnapshot(
      transport: detected,
      interfaceSignature: parts.join('|'),
      observedAtUtc: DateTime.now().toUtc(),
    );
  } catch (_) {
    return NetworkConnectivitySnapshot(
      transport: NetworkTransportType.unknown,
      interfaceSignature: 'unknown',
      observedAtUtc: DateTime.now().toUtc(),
    );
  }
}

/// Attaches a Smart DNS-enabled `IOHttpClientAdapter` to [dio].
///
/// Uses `HttpClient.connectionFactory` so that:
/// 1. Every hostname lookup routes through [DnsFailoverManager] (Cache ->
///    System DNS -> Cloudflare DoH -> Google DoH).
/// 2. TCP connects directly to the validated resolved IP address.
/// 3. `dart:io` upgrades HTTPS connections to `SecureSocket` using the original
///    `uri.host` for TLS SNI and strict X.509 hostname verification.
void platformConfigureDioAdapter(
  Dio dio,
  DnsFailoverManager failoverManager,
  NetworkConfig config,
) {
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient()..connectionTimeout = config.connectTimeout;
      // Security: NEVER override badCertificateCallback.

      client.connectionFactory =
          (Uri uri, String? proxyHost, int? proxyPort) async {
            if (proxyHost != null && proxyHost.isNotEmpty) {
              return Socket.startConnect(proxyHost, proxyPort ?? 80);
            }

            final port = uri.hasPort
                ? uri.port
                : (uri.scheme == 'https' ? 443 : 80);

            final resolution = await failoverManager.resolveHost(uri.host);
            if (resolution.addresses.isEmpty) {
              throw DnsResolutionException(
                host: uri.host,
                message: 'No valid IP addresses resolved for ${uri.host}.',
              );
            }

            // When System DNS succeeded for HTTPS, connect by hostname so TLS
            // SNI and strict X.509 certificate hostname checks match `uri.host`.
            if (uri.scheme.toLowerCase() == 'https' &&
                resolution.source == DnsResolverType.system) {
              return _connectWithOptionalTls(uri.host, port, uri);
            }

            // Use the primary validated address (IPv4 preferred when dual-stack
            // is available, IPv6 used automatically on IPv6-only networks).
            final selected = InternetAddress(resolution.addresses.first.address);
            return _connectWithOptionalTls(selected, port, uri);
          };

      return client;
    },
  );
}
