import 'dart:async';

enum NetworkTransportType {
  wifi,
  mobile,
  ethernet,
  offline,
  unknown,
}

class NetworkConnectivitySnapshot {
  const NetworkConnectivitySnapshot({
    required this.transport,
    required this.interfaceSignature,
    required this.observedAtUtc,
  });

  final NetworkTransportType transport;
  final String interfaceSignature;
  final DateTime observedAtUtc;

  bool get isOnline => transport != NetworkTransportType.offline;

  bool hasNetworkChangedFrom(NetworkConnectivitySnapshot previous) {
    return transport != previous.transport ||
        interfaceSignature != previous.interfaceSignature;
  }
}

typedef ConnectivityProbeFn = Future<NetworkConnectivitySnapshot> Function();

/// Monitors device network state and Wi-Fi / mobile / offline transitions
/// without excessive background polling. Probes on demand (e.g. before retry
/// or on app lifecycle resume) and notifies listeners on interface changes.
class NetworkConnectivityMonitor {
  NetworkConnectivityMonitor({
    ConnectivityProbeFn? probeFn,
  }) : _probeFn = probeFn ?? _defaultUnknownProbe;

  final ConnectivityProbeFn _probeFn;
  final StreamController<NetworkConnectivitySnapshot> _controller =
      StreamController<NetworkConnectivitySnapshot>.broadcast();

  NetworkConnectivitySnapshot? _current;

  NetworkConnectivitySnapshot? get current => _current;

  Stream<NetworkConnectivitySnapshot> get onConnectivityChanged =>
      _controller.stream;

  /// Probes the current network interfaces and emits an event if the active
  /// transport or interface signature changed.
  Future<NetworkConnectivitySnapshot> refresh() async {
    final next = await _probeFn();
    final previous = _current;
    _current = next;
    if (previous == null || next.hasNetworkChangedFrom(previous)) {
      if (!_controller.isClosed) {
        _controller.add(next);
      }
    }
    return next;
  }

  /// Directly updates state (useful for platform hooks and deterministic tests).
  void reportState(NetworkConnectivitySnapshot snapshot) {
    final previous = _current;
    _current = snapshot;
    if (previous == null || snapshot.hasNetworkChangedFrom(previous)) {
      if (!_controller.isClosed) {
        _controller.add(snapshot);
      }
    }
  }

  Future<bool> isOnline() async {
    final snap = _current ?? await refresh();
    return snap.isOnline;
  }

  void dispose() {
    _controller.close();
  }

  static Future<NetworkConnectivitySnapshot> _defaultUnknownProbe() async {
    return NetworkConnectivitySnapshot(
      transport: NetworkTransportType.unknown,
      interfaceSignature: 'unknown',
      observedAtUtc: DateTime.now().toUtc(),
    );
  }
}
