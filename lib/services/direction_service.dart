import 'package:flutter/foundation.dart';

/// Destination of the single active in-app route.
class DirectionTarget {
  const DirectionTarget({
    this.accountId,
    required this.name,
    required this.lat,
    required this.lng,
    this.ref,
  });

  final int? accountId;
  final String name;
  final double lat;
  final double lng;

  /// Optional order/job identifier that owns this route (e.g. market_15,
  /// chat_order_4, broadcast_11). The route is cleared when that order ends.
  final String? ref;
}

/// Only one route can be active at a time. Starting a new one must explicitly
/// replace (stop) the previous one; the UI asks for confirmation first.
class DirectionService extends ChangeNotifier {
  DirectionService._();

  static final DirectionService instance = DirectionService._();

  DirectionTarget? _active;
  bool _navigating = false;
  bool directionsOpen = false;

  DirectionTarget? get active => _active;

  bool get hasActive => _active != null;

  /// True once "Mulai" was pressed; stays true when the page is closed and
  /// reopened from the app header.
  bool get navigating => _navigating;

  void start(DirectionTarget target) {
    _active = target;
    notifyListeners();
  }

  void setNavigating(bool value) {
    if (_navigating == value) return;
    _navigating = value;
    notifyListeners();
  }

  void stop() {
    if (_active == null && !_navigating) return;
    _active = null;
    _navigating = false;
    notifyListeners();
  }

  /// Stops the route only when it belongs to [ref] (order/job identifier).
  void stopIfRef(String ref) {
    if (_active?.ref == ref) stop();
  }
}
