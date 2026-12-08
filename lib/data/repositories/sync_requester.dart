import 'dart:async';

import 'package:suvamove/data/sync/sync_service.dart';

/// Abstraction used by repositories to request a debounced background sync
/// after writing to Drift.
abstract interface class SyncRequester {
  /// Schedules a debounced sync cycle.
  void requestSync();
}

/// No-op [SyncRequester] for unit tests that only inspect repository writes.
class NoOpSyncRequester implements SyncRequester {
  /// Creates a [NoOpSyncRequester].
  const NoOpSyncRequester();

  @override
  void requestSync() {}
}

/// [SyncRequester] that debounces requests before calling [SyncService.syncNow].
class DebouncedSyncRequester implements SyncRequester {
  /// Creates a [DebouncedSyncRequester].
  DebouncedSyncRequester(
    this._syncService, {
    this.debounce = const Duration(seconds: 2),
  });

  final SyncService _syncService;

  /// Debounce duration before triggering sync.
  final Duration debounce;

  Timer? _timer;

  @override
  void requestSync() {
    _timer?.cancel();
    _timer = Timer(debounce, () {
      _syncService.syncNow(manual: false);
    });
  }

  /// Cancels any pending debounced sync request.
  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
