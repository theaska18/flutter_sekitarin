import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/map/marker_cluster.dart';

void main() {
  test('identical points collapse into one cluster', () {
    final clusters = clusterByScreenDistance<int>(
      items: [1, 2, 3],
      project: (_) => const Offset(40, 40),
      priority: (_) => 2,
    );
    expect(clusters.length, 1);
    expect(clusters.first, [1, 2, 3]);
  });

  test('places farther than the radius stay separate', () {
    final offsets = {
      1: const Offset(0, 0),
      2: const Offset(200, 0),
      3: const Offset(400, 0),
    };
    final clusters = clusterByScreenDistance<int>(
      items: [1, 2, 3],
      project: (item) => offsets[item]!,
      priority: (_) => 2,
    );
    expect(clusters.length, 3);
  });

  test('nearby places join the same cluster and own accounts seed it', () {
    final offsets = {
      1: const Offset(40, 0), // other business
      2: const Offset(10, 0), // own account, slightly left
      3: const Offset(45, 25), // close to both
      4: const Offset(500, 0), // far away
    };
    final priorities = {1: 2, 2: 0, 3: 2, 4: 2};
    final clusters = clusterByScreenDistance<int>(
      items: [1, 2, 3, 4],
      project: (item) => offsets[item]!,
      priority: (item) => priorities[item]!,
    );
    expect(clusters.length, 2);
    expect(clusters.first.first, 2);
    expect(clusters.first.toSet(), {1, 2, 3});
    expect(clusters.last, [4]);
  });

  test('a single item is returned as its own cluster', () {
    final clusters = clusterByScreenDistance<int>(
      items: [7],
      project: (_) => Offset.zero,
      priority: (_) => 0,
    );
    expect(clusters, [
      [7],
    ]);
  });
}
