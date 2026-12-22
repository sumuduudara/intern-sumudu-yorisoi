import 'dart:math' as math;
import 'dart:ui';

/// One-dimensional floor rolling with friction and damped wall collisions.
/// Positions/velocities are room fractions, independent of pet/artwork/provider.
class PetRoomRoll {
  PetRoomRoll({
    required this.id,
    required this.velocity,
    this.drag = .065,
    this.minimum = .085,
    this.maximum = .60,
    this.restitution = .70,
    this.delay = const Duration(milliseconds: 500),
  }) {
    if (id.isEmpty ||
        !velocity.isFinite ||
        !drag.isFinite ||
        drag <= 0 ||
        !minimum.isFinite ||
        !maximum.isFinite ||
        !restitution.isFinite ||
        minimum < 0 ||
        maximum > 1 ||
        minimum >= maximum ||
        restitution < 0 ||
        restitution > 1 ||
        delay < Duration.zero) {
      throw ArgumentError('Invalid room rolling configuration.');
    }
  }
  final String id;
  final double velocity, drag, minimum, maximum, restitution;
  final Duration delay;

  Offset at(Offset start, Duration elapsed) {
    var t = math.max(0.0, (elapsed - delay).inMicroseconds / 1000000);
    var x = start.dx.clamp(minimum, maximum).toDouble();
    var v = velocity;
    while (t > .000001 && v.abs() > .000001) {
      final sign = v.sign;
      final distance = sign > 0 ? maximum - x : x - minimum;
      final stopTime = v.abs() / drag;
      final discriminant = v * v - 2 * drag * distance;
      final hitTime = discriminant >= 0
          ? (v.abs() - math.sqrt(discriminant)) / drag
          : double.infinity;
      final dt = math.min(t, math.min(stopTime, hitTime));
      x += v * dt - sign * drag * dt * dt / 2;
      t -= dt;
      v -= sign * drag * dt;
      if (hitTime <= dt + .000001) {
        x = sign > 0 ? maximum : minimum;
        v = -v * restitution;
      } else if (stopTime <= dt + .000001) {
        v = 0;
      }
    }
    return Offset(x.clamp(minimum, maximum).toDouble(), start.dy);
  }
}
