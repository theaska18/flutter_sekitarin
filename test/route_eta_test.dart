import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/common.dart';

void main() {
  test('realistic route duration clamps optimistic router time', () {
    final short = realisticRouteSeconds(2500, 60);
    // 2.5 km cannot be done in 1 minute (~150 km/h).
    expect(short, greaterThan(400));

    final long = realisticRouteSeconds(25500, 0);
    // 25.5 km takes at least ~35 minutes even at night.
    expect(long, greaterThan(2000));
  });

  test('a very slow router duration is kept', () {
    expect(realisticRouteSeconds(2500, 20000), greaterThanOrEqualTo(20000));
  });

  test('zero distance returns router duration', () {
    expect(realisticRouteSeconds(0, 321), 321);
  });
}
