import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Tracks whether the device currently has a network interface (Wi-Fi, mobile
/// data, ethernet). Used to show the full-screen "no internet" state instead of
/// letting every screen fail with its own error.
class NetworkStatus extends ChangeNotifier {
  NetworkStatus({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _recheck;
  bool _online = true;
  bool _disposed = false;

  bool get online => _online;

  void start() {
    _subscription = _connectivity.onConnectivityChanged.listen(_apply);
    unawaited(checkNow());
  }

  Future<void> checkNow() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _apply(results);
    } catch (_) {
      // Keep the previous state when the platform cannot answer.
    }
  }

  void _apply(List<ConnectivityResult> results) {
    final hasTransport =
        results.any((result) => result != ConnectivityResult.none);
    _set(hasTransport);
  }

  void _set(bool value) {
    if (_disposed) return;
    if (_online == value) {
      if (!value) _scheduleRecheck();
      return;
    }
    _online = value;
    if (value) {
      _recheck?.cancel();
      _recheck = null;
    } else {
      _scheduleRecheck();
    }
    notifyListeners();
  }

  /// Some Android builds do not emit a change event when data comes back, so
  /// poll the platform while offline.
  void _scheduleRecheck() {
    _recheck ??= Timer.periodic(
      const Duration(seconds: 3),
      (_) => checkNow(),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _recheck?.cancel();
    super.dispose();
  }
}
