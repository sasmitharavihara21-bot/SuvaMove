import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Abstraction over network connectivity checks for testability.
abstract interface class ConnectivityChecker {
  /// Returns `true` when the device has at least one active network interface.
  Future<bool> isConnected();

  /// Emits `true` when connected and `false` when offline.
  Stream<bool> get onConnectivityChanged;
}

/// [ConnectivityChecker] backed by `connectivity_plus`.
class ConnectivityPlusChecker implements ConnectivityChecker {
  /// Creates a [ConnectivityPlusChecker].
  ConnectivityPlusChecker({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  @override
  Future<bool> isConnected() async {
    final results = await _connectivity.checkConnectivity();
    return _hasConnection(results);
  }

  @override
  Stream<bool> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged.map(_hasConnection).distinct();
}

/// Coordinates automatic sync triggers: initial sign-in, connectivity
/// restoration, debounced local writes, and a 15-minute periodic timer.
class SyncTrigger {
  /// Creates a [SyncTrigger].
  SyncTrigger({
    required this.connectivity,
    required this.onSyncRequested,
    required this.localWriteStream,
    this.debounceDuration = const Duration(seconds: 2),
    this.periodicInterval = const Duration(minutes: 15),
  });

  /// Connectivity checker used to detect `none -> connected` transitions.
  final ConnectivityChecker connectivity;

  /// Callback invoked when a sync cycle should run.
  final Future<void> Function({bool resetFailed}) onSyncRequested;

  /// Stream that emits whenever a local synced table changes.
  final Stream<void> Function(String uid) localWriteStream;

  /// Debounce window after local writes.
  final Duration debounceDuration;

  /// Periodic foreground sync interval.
  final Duration periodicInterval;

  StreamSubscription<bool>? _connectivitySub;
  StreamSubscription<void>? _writeSub;
  Timer? _debounceTimer;
  Timer? _periodicTimer;
  bool _wasConnected = true;
  bool _started = false;

  /// Starts listening for sync triggers for [uid] and runs an initial sync.
  Future<void> start(String uid) async {
    stop();
    _started = true;
    _wasConnected = await connectivity.isConnected();

    _connectivitySub = connectivity.onConnectivityChanged.listen((connected) {
      if (!_started) return;
      final restored = !_wasConnected && connected;
      _wasConnected = connected;
      if (restored) {
        onSyncRequested(resetFailed: false);
      }
    });

    _writeSub = localWriteStream(uid).listen((_) {
      if (!_started) return;
      _debounceTimer?.cancel();
      _debounceTimer = Timer(debounceDuration, () {
        if (_started) {
          onSyncRequested(resetFailed: false);
        }
      });
    });

    _periodicTimer = Timer.periodic(periodicInterval, (_) {
      if (_started) {
        onSyncRequested(resetFailed: false);
      }
    });

    await onSyncRequested(resetFailed: true);
  }

  /// Cancels all subscriptions, timers, and pending debounces.
  void stop() {
    _started = false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _writeSub?.cancel();
    _writeSub = null;
  }
}
