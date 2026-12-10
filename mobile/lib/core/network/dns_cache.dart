import 'network_config.dart';

/// Represents a validated resolved IP address with its address family.
class ResolvedIpAddress {
  const ResolvedIpAddress({
    required this.address,
    required this.isIpv6,
  });

  final String address;
  final bool isIpv6;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResolvedIpAddress &&
          address == other.address &&
          isIpv6 == other.isIpv6;

  @override
  int get hashCode => Object.hash(address, isIpv6);

  @override
  String toString() => address;
}

/// A TTL-bounded DNS cache entry for a single hostname.
class DnsCacheEntry {
  const DnsCacheEntry({
    required this.host,
    required this.addresses,
    required this.source,
    required this.resolvedAtUtc,
    required this.expiresAtUtc,
  });

  final String host;
  final List<ResolvedIpAddress> addresses;
  final DnsResolverType source;
  final DateTime resolvedAtUtc;
  final DateTime expiresAtUtc;

  bool isExpiredAt(DateTime nowUtc) => !nowUtc.isBefore(expiresAtUtc);

  Duration remainingTtl(DateTime nowUtc) {
    final diff = expiresAtUtc.difference(nowUtc);
    return diff.isNegative ? Duration.zero : diff;
  }
}

/// Lightweight, bounded, TTL-aware in-memory DNS cache.
///
/// Designed for low-end Android devices: caps maximum entries to prevent
/// unbounded memory growth and automatically evicts expired records.
class DnsCache {
  DnsCache({
    this.maxEntries = 64,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final int maxEntries;
  final DateTime Function() _clock;
  final Map<String, DnsCacheEntry> _entries = <String, DnsCacheEntry>{};

  DnsCacheEntry? getValid(String host) {
    final key = _normalizeHost(host);
    final entry = _entries[key];
    if (entry == null) return null;
    if (entry.isExpiredAt(_clock())) {
      _entries.remove(key);
      return null;
    }
    return entry;
  }

  void put({
    required String host,
    required List<ResolvedIpAddress> addresses,
    required DnsResolverType source,
    required Duration ttl,
  }) {
    if (addresses.isEmpty) return;
    final key = _normalizeHost(host);
    final now = _clock();

    _evictExpired(now);
    if (_entries.length >= maxEntries && !_entries.containsKey(key)) {
      _entries.remove(_entries.keys.first);
    }

    _entries[key] = DnsCacheEntry(
      host: key,
      addresses: List<ResolvedIpAddress>.unmodifiable(addresses),
      source: source,
      resolvedAtUtc: now,
      expiresAtUtc: now.add(ttl),
    );
  }

  void invalidateHost(String host) {
    _entries.remove(_normalizeHost(host));
  }

  void clear() {
    _entries.clear();
  }

  int get length {
    _evictExpired(_clock());
    return _entries.length;
  }

  void _evictExpired(DateTime now) {
    _entries.removeWhere((_, entry) => entry.isExpiredAt(now));
  }

  String _normalizeHost(String host) => host.trim().toLowerCase();
}
