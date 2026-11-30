import 'package:flutter/foundation.dart';

/// Destination of the single active in-app route.
class DirectionTarget {
  const DirectionTarget({
    this.accountId,
    required this.name,
    required this.lat,
    required this.lng,
  });

  final int? accountId;
  final String name;
  final double lat;
  final double lng;
}

/// Only one route can be active at a time. Starting a new one must explicitly
/// replace (stop) the previous one; the UI asks for confirmation first.
class DirectionService extends ChangeNotifier {
  DirectionService._();

  static final DirectionService instance = DirectionService._();

  DirectionTarget? _active;

  DirectionTarget? get active => _active;

  bool get hasActive => _active != null;

  void start(DirectionTarget target) {
    _active = target;
    notifyListeners();
  }

  void stop() {
    if (_active == null) return;
    _active = null;
    notifyListeners();
  }
}
