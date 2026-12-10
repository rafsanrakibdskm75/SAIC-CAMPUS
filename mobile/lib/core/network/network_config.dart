import '../config/app_config.dart';

/// Identifies each DNS resolution layer in the failover hierarchy.
enum DnsResolverType {
  system,
  cloudflareDoh,
  googleDoh,
}

/// Configuration for a DNS-over-HTTPS (DoH) provider, including secure
/// anycast bootstrap IP addresses used only if system DNS fails to resolve
/// the DoH provider hostname itself. TLS SNI and X.509 certificate hostname
/// verification are ALWAYS preserved against [endpoint.host].
class DohProviderConfig {
  const DohProviderConfig({
    required this.type,
    required this.name,
    required this.endpointUrl,
    required this.bootstrapAddresses,
  });

  final DnsResolverType type;
  final String name;
  final String endpointUrl;
  final List<String> bootstrapAddresses;

  Uri get endpoint => Uri.parse(endpointUrl);
}

/// Centralized networking, DNS failover, caching, circuit-breaker, and retry
/// configuration for SAIC CAMPUS.
class NetworkConfig {
  NetworkConfig({
    required this.apiBaseUrl,
    this.connectTimeout = AppConfig.connectTimeout,
    this.receiveTimeout = AppConfig.receiveTimeout,
    this.sendTimeout = const Duration(seconds: 20),
    this.systemDnsTimeout = const Duration(seconds: 3),
    this.dohTimeout = const Duration(seconds: 4),
    this.minCacheTtl = const Duration(seconds: 30),
    this.maxCacheTtl = const Duration(hours: 1),
    this.defaultCacheTtl = const Duration(minutes: 5),
    this.maxRetryAttempts = 3,
    this.initialRetryBackoff = const Duration(milliseconds: 350),
    this.maxRetryBackoff = const Duration(seconds: 4),
    this.circuitBreakerFailureThreshold = 2,
    this.circuitBreakerCooldown = const Duration(seconds: 45),
    this.systemDnsRecoveryInterval = const Duration(minutes: 2),
    this.enableDiagnosticsLogging = false,
    DohProviderConfig? primaryDoh,
    DohProviderConfig? secondaryDoh,
  }) : primaryDoh = primaryDoh ?? defaultCloudflareDoh,
       secondaryDoh = secondaryDoh ?? defaultGoogleDoh;

  factory NetworkConfig.defaults() {
    return NetworkConfig(apiBaseUrl: AppConfig.apiBaseUrl);
  }

  static const DohProviderConfig defaultCloudflareDoh = DohProviderConfig(
    type: DnsResolverType.cloudflareDoh,
    name: 'Cloudflare DoH',
    endpointUrl: 'https://cloudflare-dns.com/dns-query',
    bootstrapAddresses: <String>[
      '1.1.1.1',
      '1.0.0.1',
      '2606:4700:4700::1111',
      '2606:4700:4700::1001',
    ],
  );

  static const DohProviderConfig defaultGoogleDoh = DohProviderConfig(
    type: DnsResolverType.googleDoh,
    name: 'Google DoH',
    endpointUrl: 'https://dns.google/resolve',
    bootstrapAddresses: <String>[
      '8.8.8.8',
      '8.8.4.4',
      '2001:4860:4860::8888',
      '2001:4860:4860::8844',
    ],
  );

  final String apiBaseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sendTimeout;
  final Duration systemDnsTimeout;
  final Duration dohTimeout;
  final Duration minCacheTtl;
  final Duration maxCacheTtl;
  final Duration defaultCacheTtl;
  final int maxRetryAttempts;
  final Duration initialRetryBackoff;
  final Duration maxRetryBackoff;
  final int circuitBreakerFailureThreshold;
  final Duration circuitBreakerCooldown;
  final Duration systemDnsRecoveryInterval;
  final bool enableDiagnosticsLogging;
  final DohProviderConfig primaryDoh;
  final DohProviderConfig secondaryDoh;

  Uri get apiBaseUri => Uri.parse(apiBaseUrl);
  String get apiHost => apiBaseUri.host;

  Duration clampTtl(Duration rawTtl) {
    if (rawTtl < minCacheTtl) return minCacheTtl;
    if (rawTtl > maxCacheTtl) return maxCacheTtl;
    return rawTtl;
  }
}
