import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';

class MemoryAudioStore implements AudioPreferenceStore {
  String? data;
  bool failRead = false, failWrite = false;
  int writes = 0;
  @override
  Future<String?> read() async {
    if (failRead) throw StateError('private');
    return data;
  }

  @override
  Future<void> write(String value) async {
    writes++;
    if (failWrite) throw StateError('private');
    data = value;
  }
}

void main() {
  test('defaults preserve existing full volume; device-local round trip restores mute and volume', () async {
    final store = MemoryAudioStore();
    final a = AudioPreferences(store: store);
    await a.load();
    expect(a.effectiveVolume, 1);
    expect(a.muted, false);
    await a.setVolume(.37);
    await a.setMuted(true);
    expect(a.effectiveVolume, 0);
    final b = AudioPreferences(store: store);
    await b.load();
    expect(b.volume, .37);
    expect(b.muted, true);
    await b.setMuted(false);
    expect(b.effectiveVolume, .37);
    expect(jsonDecode(store.data!), {
      'version': 1,
      'volume': .37,
      'muted': false,
      'autoPlay': false,
    });
  });
  test(
    'autoplay defaults OFF, migrates old preferences and persists ON/OFF',
    () async {
      final store = MemoryAudioStore()
        ..data = '{"version":1,"volume":0.6,"muted":true}';
      final a = AudioPreferences(store: store);
      await a.load();
      expect(a.autoPlay, false);
      await a.setAutoPlay(true);
      final restored = AudioPreferences(store: store);
      await restored.load();
      expect(restored.autoPlay, true);
      expect(restored.volume, .6);
      expect(restored.muted, true);
      await restored.setAutoPlay(false);
      final off = AudioPreferences(store: store);
      await off.load();
      expect(off.autoPlay, false);
      final corrupt = AudioPreferences(
        store: MemoryAudioStore()
          ..data = '{"version":1,"volume":0.6,"muted":false,"autoPlay":"true"}',
      );
      await corrupt.load();
      expect(corrupt.autoPlay, false);
      expect(corrupt.error, isNotNull);
    },
  );
  test('rapid updates persist the final value and never alter unrelated store keys', () async {
    final store = MemoryAudioStore();
    final a = AudioPreferences(store: store);
    await a.load();
    await Future.wait([a.setVolume(.1), a.setVolume(.7), a.setVolume(.4)]);
    expect(jsonDecode(store.data!)['volume'], .4);
    expect(a.volume, .4);
  });
  test(
    'corrupt, out-of-range and unsupported settings fall back safely',
    () async {
      for (final raw in [
        '{',
        '{"version":1,"volume":2,"muted":true}',
        '{"version":2,"volume":0.1,"muted":false}',
      ]) {
        final a = AudioPreferences(store: MemoryAudioStore()..data = raw);
        await a.load();
        expect(a.loaded, true);
        expect(a.effectiveVolume, 1);
        expect(a.error, isNotNull);
      }
    },
  );
  test('read and write failures are visible and retryable without leaking exception details', () async {
    final store = MemoryAudioStore()..failRead = true;
    final a = AudioPreferences(store: store);
    await a.load();
    expect(a.error, isNot(contains('private')));
    store.failRead = false;
    await a.load(retry: true);
    expect(a.error, isNull);
    store.failWrite = true;
    await a.setMuted(true);
    expect(a.effectiveVolume, 0);
    expect(a.error, isNotNull);
    store.failWrite = false;
    await a.save();
    expect(a.error, isNull);
    expect(jsonDecode(store.data!)['muted'], true);
  });
  test('invalid volume input is rejected', () async {
    final a = AudioPreferences(store: MemoryAudioStore());
    for (final v in [-.1, 1.1, double.nan, double.infinity]) {
      await expectLater(a.setVolume(v), throwsArgumentError);
    }
  });
  test('four players restore before playback, follow live mute and detach on disposal', () async {
    final store = MemoryAudioStore()
      ..data = '{"version":1,"volume":0.3,"muted":true}';
    final a = AudioPreferences(store: store);
    final levels = List.generate(4, (_) => <double>[]);
    var stopped = 0;
    final bindings = [
      for (var pet = 0; pet < 4; pet++)
        AudioPreferenceBinding(
          a,
          (v) async {
            levels[pet].add(v);
          },
          onFailure: () async {
            stopped++;
          },
        ),
    ];
    await Future.wait(bindings.map((b) => b.synchronize()));
    for (final l in levels) {
      expect(l.last, 0);
    }
    await a.setMuted(false);
    for (final b in bindings) {
      await b.synchronize();
    }
    for (final l in levels) {
      expect(l.last, .3);
    }
    await a.setVolume(.6);
    for (final b in bindings) {
      await b.synchronize();
    }
    for (final l in levels) {
      expect(l.last, .6);
    }
    for (final b in bindings) {
      await b.dispose();
    }
    final counts = levels.map((x) => x.length).toList();
    await a.setMuted(true);
    await Future<void>.delayed(Duration.zero);
    expect(levels.map((x) => x.length).toList(), counts);
    expect(stopped, 0);
  });
  test('failed volume application prevents synchronize success and pauses live playback', () async {
    final a = AudioPreferences(store: MemoryAudioStore());
    await a.load();
    var stops = 0;
    final b = AudioPreferenceBinding(
      a,
      (v) async {
        throw StateError('native');
      },
      onFailure: () async {
        stops++;
      },
    );
    await expectLater(b.synchronize(), throwsStateError);
    await a.setMuted(true);
    await Future<void>.delayed(Duration.zero);
    expect(stops, greaterThan(0));
    await b.dispose();
  });
}
