import 'package:dio/dio.dart';

import 'dns_cache.dart';
import 'dns_failover_manager.dart';
import 'network_config.dart';
import 'network_connectivity_monitor.dart';
import 'smart_dns_resolver.dart';

/// Web / non-IO stub. Browsers manage DNS internally (including browser DoH)
/// and do not expose raw TCP sockets or custom DNS resolution APIs.
Future<List<ResolvedIpAddress>> platformSystemDnsLookup(
  String host,
  Duration timeout,
) async {
  return const <ResolvedIpAddress>[];
}

Future<DohQueryResponse> platformPerformDohQuery(
  DohProviderConfig provider,
  String host,
  String recordType,
  Duration timeout,
  NetworkConfig config,
) async {
  return DohQueryResponse(
    addresses: const <ResolvedIpAddress>[],
    ttl: config.defaultCacheTtl,
  );
}

Future<NetworkConnectivitySnapshot> platformProbeConnectivity() async {
  return NetworkConnectivitySnapshot(
    transport: NetworkTransportType.unknown,
    interfaceSignature: 'web',
    observedAtUtc: DateTime.now().toUtc(),
  );
}

void platformConfigureDioAdapter(
  Dio dio,
  DnsFailoverManager failoverManager,
  NetworkConfig config,
) {
  // No-op on Web: default BrowserHttpClientAdapter is preserved.
}
