import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_walk_route.dart';

void main() {
  test(
    'visits both sides with varied destinations and quiet resting times',
    () {
      final route = CatRoomWalkRoute(random: math.Random(13));
      var x = .52;
      final destinations = <double>[];
      final rests = <int>{};
      for (var i = 0; i < 40; i++) {
        final leg = route.next(x);
        expect(leg.targetX, inInclusiveRange(.28, .72));
        expect(leg.targetX, i.isEven ? greaterThan(x) : lessThan(x));
        if (i >= 2) {
          expect(
            (leg.targetX - destinations[i - 2]).abs(),
            greaterThanOrEqualTo(.0399),
          );
        }
        expect(leg.rest.inSeconds, inInclusiveRange(10, 18));
        expect(leg.duration.inMilliseconds % 1500, 0);
        expect(leg.duration.inSeconds, greaterThanOrEqualTo(3));
        final averageSpeed =
            (leg.targetX - x).abs() / (leg.duration.inMilliseconds / 1000);
        expect(averageSpeed, lessThanOrEqualTo(.045));
        destinations.add(leg.targetX);
        rests.add(leg.rest.inSeconds);
        x = leg.targetX;
      }
      expect(destinations.toSet().length, greaterThan(12));
      expect(rests.length, greaterThan(3));
    },
  );

  test(
    'interrupted legs plan from the actual location, never a reset position',
    () {
      final route = CatRoomWalkRoute(random: math.Random(7));
      route.next(.52);
      final left = route.next(.54);
      expect(left.targetX, lessThan(.54));
      expect(left.duration.inMilliseconds, greaterThanOrEqualTo(3000));
      final right = route.next(.53);
      expect(right.targetX, greaterThan(.53));
    },
  );
}
