import 'dart:ui';

/// Groups [items] whose projected screen positions are within [radius] pixels
/// of a cluster seed.
///
/// Lower [priority] values seed a cluster first (for example the user's own
/// account), and the iteration is otherwise stable, so the result does not
/// reshuffle between rebuilds. Screen distance is used instead of metres so
/// the grouping matches what is visible on the map at the current zoom.
List<List<T>> clusterByScreenDistance<T>({
  required List<T> items,
  required Offset Function(T item) project,
  required int Function(T item) priority,
  double radius = 52,
}) {
  if (items.length <= 1)
    return [
      for (final item in items) [item]
    ];
  final ordered = List<T>.of(items);
  final order = <T, int>{for (var i = 0; i < items.length; i++) items[i]: i};
  ordered.sort((a, b) {
    final byPriority = priority(a).compareTo(priority(b));
    if (byPriority != 0) return byPriority;
    return order[a]!.compareTo(order[b]!);
  });
  final used = <T>{};
  final clusters = <List<T>>[];
  for (final seed in ordered) {
    if (used.contains(seed)) continue;
    final seedOffset = project(seed);
    final members = <T>[seed];
    used.add(seed);
    for (final other in ordered) {
      if (used.contains(other)) continue;
      if ((project(other) - seedOffset).distance <= radius) {
        members.add(other);
        used.add(other);
      }
    }
    clusters.add(members);
  }
  return clusters;
}
