import 'dart:math' as math;

import 'speech_envelope.dart';

/// Dolphin-only port of the visually approved fixed-base preview controller.
/// Cat/Rabbit/Dog retain their existing timing and artwork implementations.
class DolphinMouthMotion {
  MouthState state = MouthState.closed;
  double filtered = 0;
  double openness = 0;
  double _silenceMs = 0;
  double _holdMs = 1000;
  MouthState _candidate = MouthState.closed;
  double _candidateMs = 0;

  void reset() {
    state = MouthState.closed;
    filtered = 0;
    openness = 0;
    _silenceMs = 0;
    _holdMs = 1000;
    _candidate = MouthState.closed;
    _candidateMs = 0;
  }

  void update(double level, Duration elapsed, {required bool audible}) {
    if (!audible) {
      reset();
      return;
    }
    level = level.isFinite ? level.clamp(0.0, 1.0) : 0;
    final dt = (elapsed.inMicroseconds / 1000).clamp(0.0, 80.0);
    _silenceMs = level <= .02 ? _silenceMs + dt : 0;
    if (_silenceMs >= 65) {
      reset();
      _silenceMs = 65;
      return;
    }
    final tau = level > filtered ? 45 : 90;
    filtered += (level - filtered) * (1 - math.exp(-dt / tau));
    _holdMs += dt;
    var target = state;
    if (state == MouthState.closed && filtered > .18) {
      target = MouthState.halfOpen;
    }
    if (state == MouthState.halfOpen) {
      target = filtered > .62
          ? MouthState.open
          : filtered < .10
          ? MouthState.closed
          : MouthState.halfOpen;
    }
    if (state == MouthState.open && filtered < .43) {
      target = MouthState.halfOpen;
    }
    if (target != _candidate) {
      _candidate = target;
      _candidateMs = 0;
    } else {
      _candidateMs += dt;
    }
    final delay = target == MouthState.closed
        ? 65
        : target == MouthState.halfOpen && state == MouthState.open
        ? 60
        : 32;
    if (target != state && _candidateMs >= delay && _holdMs >= 90) {
      state = target;
      _holdMs = 0;
      _candidateMs = 0;
    }
    final goal = switch (state) {
      MouthState.closed => 0.0,
      MouthState.halfOpen => .42,
      MouthState.open => 1.0,
    };
    openness += (goal - openness) * (1 - math.exp(-dt / 50));
    if (openness < .001) openness = 0;
  }
}
