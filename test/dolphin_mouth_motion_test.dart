import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/development/dolphin_mouth_motion.dart';
import 'package:yorisoi/development/speech_envelope.dart';

void advance(DolphinMouthMotion m, double level, int frames) {
  for (var i = 0; i < frames; i++) {
    m.update(level, const Duration(milliseconds: 16), audible: true);
  }
}

void main() {
  test('matches the approved preview controller across speech, jitter, gaps and pause', () {
    final fixture = jsonDecode(
      File('test/fixtures/dolphin_mouth_motion_v1.json').readAsStringSync(),
    ) as Map;
    final m = DolphinMouthMotion();
    for (final sample in fixture['samples'] as List) {
      for (var i = 0; i < sample['n']; i++) {
        m.update(
          (sample['level'] as num).toDouble(),
          Duration(milliseconds: sample['dt'] as int),
          audible: sample['audible'] != false,
        );
      }
      expect(m.state.name, sample['state']);
      expect(
        m.filtered,
        closeTo((sample['filtered'] as num).toDouble(), 1e-10),
      );
      expect(
        m.openness,
        closeTo((sample['openness'] as num).toDouble(), 1e-10),
      );
    }
  });
  test(
    'silence stays closed and sustained speech reaches half/open smoothly',
    () {
      final m = DolphinMouthMotion();
      advance(m, 0, 20);
      expect(m.state, MouthState.closed);
      m.update(.8, const Duration(milliseconds: 16), audible: true);
      expect(m.filtered, inExclusiveRange(0, .8));
      expect(m.openness, 0);
      advance(m, .35, 20);
      expect(m.state, MouthState.halfOpen);
      expect(m.openness, closeTo(.42, .01));
      advance(m, .9, 25);
      expect(m.state, MouthState.open);
      expect(m.openness, closeTo(1, .01));
    },
  );
  test('asymmetric thresholds prevent threshold jitter from flapping', () {
    final m = DolphinMouthMotion();
    advance(m, .9, 25);
    for (var i = 0; i < 80; i++) {
      advance(m, i.isEven ? .47 : .54, 1);
      expect(m.state, MouthState.open);
    }
    advance(m, .3, 30);
    expect(m.state, MouthState.halfOpen);
    for (var i = 0; i < 80; i++) {
      advance(m, i.isEven ? .52 : .59, 1);
      expect(m.state, MouthState.halfOpen);
    }
  });
  test('brief gaps hold the mouth, sustained silence closes it', () {
    final m = DolphinMouthMotion();
    advance(m, .9, 25);
    advance(m, 0, 2);
    expect(m.state, MouthState.open);
    advance(m, 0, 3);
    expect(m.state, MouthState.closed);
    expect(m.openness, 0);
  });
  test(
    'pause/buffering/completion closes immediately and clears past speech',
    () {
      final m = DolphinMouthMotion();
      advance(m, .9, 25);
      m.update(.9, Duration.zero, audible: false);
      expect(m.state, MouthState.closed);
      expect(m.openness, 0);
      expect(m.filtered, 0);
    },
  );
  test('invalid level and negative elapsed are safe', () {
    final m = DolphinMouthMotion();
    m.update(double.nan, const Duration(milliseconds: 16), audible: true);
    expect(m.filtered, 0);
    m.update(1, const Duration(milliseconds: -30), audible: true);
    expect(m.filtered, 0);
    expect(m.state, MouthState.closed);
  });
}
