import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import 'pet_room_roll.dart';

/// Artwork/provider-independent choreography. The room owns its clock and maps
/// these behaviors to compatible character assets; this never controls audio.
enum PetRoomBehavior {
  resting,
  walking,
  lookingAround,
  interacting,
  jumping,
  sleeping,
}

/// Optional pose intent inside an existing resting step; other rooms may ignore
/// it. This does not introduce another audio/behavior clock.
enum PetRoomPosture { standing, seated, rising, lowering }

class PetRoomStep {
  PetRoomStep({
    required this.behavior,
    required this.target,
    required this.duration,
    this.jumpHeight = 0,
    this.roll,
    this.faceRight,
    this.focusObject,
    this.posture,
  }) {
    if (!jumpHeight.isFinite ||
        jumpHeight < 0 ||
        jumpHeight > .2 ||
        duration <= Duration.zero ||
        !target.dx.isFinite ||
        !target.dy.isFinite ||
        target.dx < 0 ||
        target.dx > 1 ||
        target.dy < 0 ||
        target.dy > 1) {
      throw ArgumentError(
        'A room step needs a positive duration and room coordinates.',
      );
    }
  }

  final PetRoomBehavior behavior;
  final Offset target;
  final Duration duration;
  final double jumpHeight;
  final PetRoomRoll? roll;
  final bool? faceRight;
  final String? focusObject;
  final PetRoomPosture? posture;
}

class PetRoomBehaviorController extends ChangeNotifier {
  PetRoomBehaviorController({
    required Offset initialPosition,
    required this.nextStep,
    Duration initialRest = const Duration(seconds: 4),
    Map<String, Offset> objects = const {},
    this.walkingRampFraction,
  }) : _objects = Map.of(objects),
       _from = initialPosition,
       _step = PetRoomStep(
         behavior: PetRoomBehavior.resting,
         target: initialPosition,
         duration: initialRest,
       ) {
    if (walkingRampFraction != null &&
        (!walkingRampFraction!.isFinite ||
            walkingRampFraction! <= 0 ||
            walkingRampFraction! > .5)) {
      throw ArgumentError.value(walkingRampFraction, 'walkingRampFraction');
    }
  }

  final PetRoomStep Function(Offset position) nextStep;

  /// Optional short acceleration/deceleration with a steady middle pace.
  /// Null preserves the original whole-step easing for existing rooms.
  final double? walkingRampFraction;
  PetRoomStep _step;
  Offset _from;
  Duration _elapsed = Duration.zero;
  Duration _time = Duration.zero;
  final Map<String, Offset> _objects;
  bool _active = false;
  bool _disposed = false;

  bool get active => _active;
  PetRoomBehavior get behavior => _step.behavior;
  PetRoomStep get step => _step;
  Offset get from => _from;
  Duration get elapsed => _elapsed;
  double get progress =>
      _elapsed.inMicroseconds / _step.duration.inMicroseconds;
  Duration get time => _time;
  double get _travelProgress {
    final ramp = walkingRampFraction;
    final p = progress;
    if (_step.behavior != PetRoomBehavior.walking || ramp == null) {
      return .5 - .5 * math.cos(math.pi * p);
    }
    if (p < ramp) return p * p / (2 * ramp * (1 - ramp));
    if (p > 1 - ramp) {
      return 1 - (1 - p) * (1 - p) / (2 * ramp * (1 - ramp));
    }
    return (p - ramp / 2) / (1 - ramp);
  }

  Offset get groundPosition =>
      Offset.lerp(_from, _step.target, _travelProgress)!;
  Offset get position =>
      groundPosition -
      Offset(
        0,
        _step.behavior == PetRoomBehavior.jumping
            ? _step.jumpHeight * math.sin(math.pi * progress)
            : 0,
      );
  Offset objectPosition(String id) {
    final initial = _objects[id];
    if (initial == null) throw StateError('Unknown room object.');
    return _step.roll?.id == id ? _step.roll!.at(initial, _elapsed) : initial;
  }

  /// Pause/buffering/hidden/reduced-motion freeze time, pose and position.
  /// In particular, a paused jump must not become a seated Cat in midair.
  void setActive(bool value) {
    if (_disposed || value == _active) return;
    _active = value;
    notifyListeners();
  }

  /// Advance by visible, audible frame time, never wall-clock catch-up time.
  void advance(Duration delta) {
    if (delta < Duration.zero) throw ArgumentError.value(delta, 'delta');
    if (_disposed || !_active || delta == Duration.zero) return;
    _time += delta;
    var remaining = delta;
    while (remaining > Duration.zero) {
      final available = _step.duration - _elapsed;
      final consumed = remaining < available ? remaining : available;
      _elapsed += consumed;
      remaining -= consumed;
      if (_elapsed == _step.duration) {
        final roll = _step.roll;
        if (roll != null) _objects[roll.id] = objectPosition(roll.id);
        _from = _step.target;
        _elapsed = Duration.zero;
        final next = nextStep(_from);
        if (next.behavior != PetRoomBehavior.walking &&
            next.behavior != PetRoomBehavior.jumping &&
            next.target != _from) {
          throw StateError('Only walking/jumping may change room position.');
        }
        if (next.roll != null && !_objects.containsKey(next.roll!.id)) {
          throw StateError('Unknown rolling room object.');
        }
        _step = next;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _active = false;
    super.dispose();
  }
}
