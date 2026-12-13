import 'dart:math' as math;

/// Local debug-room choreography only; never changes audio or story state.
class CatRoomWalkRoute {
  CatRoomWalkRoute({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;
  bool _right = true;
  double? _lastLeft;
  double? _lastRight;

  CatRoomWalkLeg next(double fromX, {bool? right}) {
    final goingRight = right ?? _right;
    // Visit both sides, choosing different places to rest on each visit. These
    // limits include the full transparent PNG canvas, even on narrow screens.
    final previous = goingRight ? _lastRight : _lastLeft;
    final minimum = goingRight ? .57 : .28;
    var target = minimum + _random.nextDouble() * .15;
    if (previous != null && (target - previous).abs() < .04) {
      target = target < minimum + .075 ? minimum + .15 : minimum;
    }
    if (goingRight) {
      _lastRight = target;
    } else {
      _lastLeft = target;
    }
    _right = !goingRight;

    // Keep roughly the same gentle pace over different distances. Whole six-
    // pose cycles avoid cutting a gait short when a longer route is selected.
    final cycles = math.max(2, ((target - fromX).abs() / .045 / 1.5).ceil());
    return CatRoomWalkLeg(
      targetX: target,
      duration: Duration(milliseconds: cycles * 1500),
      rest: Duration(seconds: 10 + _random.nextInt(9)),
    );
  }
}

class CatRoomWalkLeg {
  const CatRoomWalkLeg({
    required this.targetX,
    required this.duration,
    required this.rest,
  });

  final double targetX;
  final Duration duration;
  final Duration rest;
}
