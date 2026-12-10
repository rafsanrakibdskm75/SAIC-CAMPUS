import 'network_config.dart';

enum CircuitState {
  closed,
  open,
  halfOpen,
}

class ResolverHealthSnapshot {
  const ResolverHealthSnapshot({
    required this.resolver,
    required this.state,
    required this.consecutiveFailures,
    required this.totalSuccesses,
    required this.totalFailures,
    this.lastSuccessAtUtc,
    this.lastFailureAtUtc,
    this.openUntilUtc,
  });

  final DnsResolverType resolver;
  final CircuitState state;
  final int consecutiveFailures;
  final int totalSuccesses;
  final int totalFailures;
  final DateTime? lastSuccessAtUtc;
  final DateTime? lastFailureAtUtc;
  final DateTime? openUntilUtc;
}

class _ResolverMetrics {
  int consecutiveFailures = 0;
  int totalSuccesses = 0;
  int totalFailures = 0;
  DateTime? lastSuccessAtUtc;
  DateTime? lastFailureAtUtc;
  DateTime? openUntilUtc;
}

/// Tracks DNS resolver health and enforces a per-resolver circuit breaker
/// (Closed -> Open -> Half-Open) so failed resolvers are skipped during
/// cooldown and automatically probed for recovery.
class DnsHealthMonitor {
  DnsHealthMonitor({
    required this.failureThreshold,
    required this.cooldownDuration,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final int failureThreshold;
  final Duration cooldownDuration;
  final DateTime Function() _clock;

  final Map<DnsResolverType, _ResolverMetrics> _metrics =
      <DnsResolverType, _ResolverMetrics>{
        for (final type in DnsResolverType.values) type: _ResolverMetrics(),
      };

  bool isAvailable(DnsResolverType resolver) {
    final state = stateOf(resolver);
    return state != CircuitState.open;
  }

  CircuitState stateOf(DnsResolverType resolver) {
    final m = _metrics[resolver]!;
    final openUntil = m.openUntilUtc;
    if (openUntil == null) {
      return CircuitState.closed;
    }
    if (_clock().isBefore(openUntil)) {
      return CircuitState.open;
    }
    return CircuitState.halfOpen;
  }

  void recordSuccess(DnsResolverType resolver) {
    final m = _metrics[resolver]!;
    m.consecutiveFailures = 0;
    m.totalSuccesses += 1;
    m.lastSuccessAtUtc = _clock();
    m.openUntilUtc = null;
  }

  void recordFailure(DnsResolverType resolver) {
    final m = _metrics[resolver]!;
    final now = _clock();
    m.consecutiveFailures += 1;
    m.totalFailures += 1;
    m.lastFailureAtUtc = now;
    if (m.consecutiveFailures >= failureThreshold) {
      m.openUntilUtc = now.add(cooldownDuration);
    }
  }

  /// Resets all circuit breakers (e.g., after a Wi-Fi <-> Mobile Data change
  /// so the new network's system DNS is tried first).
  void resetAll() {
    for (final m in _metrics.values) {
      m.consecutiveFailures = 0;
      m.openUntilUtc = null;
    }
  }

  void resetResolver(DnsResolverType resolver) {
    final m = _metrics[resolver]!;
    m.consecutiveFailures = 0;
    m.openUntilUtc = null;
  }

  ResolverHealthSnapshot snapshot(DnsResolverType resolver) {
    final m = _metrics[resolver]!;
    return ResolverHealthSnapshot(
      resolver: resolver,
      state: stateOf(resolver),
      consecutiveFailures: m.consecutiveFailures,
      totalSuccesses: m.totalSuccesses,
      totalFailures: m.totalFailures,
      lastSuccessAtUtc: m.lastSuccessAtUtc,
      lastFailureAtUtc: m.lastFailureAtUtc,
      openUntilUtc: m.openUntilUtc,
    );
  }

  Map<DnsResolverType, ResolverHealthSnapshot> allSnapshots() {
    return <DnsResolverType, ResolverHealthSnapshot>{
      for (final type in DnsResolverType.values) type: snapshot(type),
    };
  }
}
