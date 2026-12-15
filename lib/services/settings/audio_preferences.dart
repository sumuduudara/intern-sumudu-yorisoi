import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class AudioPreferenceStore {
  Future<String?> read();
  Future<void> write(String value);
}

class LocalAudioPreferenceStore implements AudioPreferenceStore {
  static const key = 'yorisoi.audio_preferences.v1';
  SharedPreferencesAsync get _storage => SharedPreferencesAsync();
  @override
  Future<String?> read() => _storage.getString(key);
  @override
  Future<void> write(String value) => _storage.setString(key, value);
}

/// Device/browser-origin preferences only; never stores account/emotion data.
class AudioPreferences extends ChangeNotifier {
  AudioPreferences({AudioPreferenceStore? store})
    : _store = store ?? LocalAudioPreferenceStore();
  static final instance = AudioPreferences();
  final AudioPreferenceStore _store;
  Future<void>? _initialization;
  Future<void> _writes = Future.value();
  double volume = 1;
  bool muted = false;
  bool autoPlay = false;
  bool loaded = false;
  String? error;
  double get effectiveVolume => muted ? 0 : volume;

  Future<void> load({bool retry = false}) {
    if (retry) _initialization = null;
    return _initialization ??= _read();
  }

  Future<void> _read() async {
    try {
      final raw = await _store.read();
      if (raw != null) {
        final data = jsonDecode(raw);
        final level = data['volume'];
        if (data['version'] != 1 ||
            level is! num ||
            !level.isFinite ||
            level < 0 ||
            level > 1 ||
            data['muted'] is! bool ||
            (data.containsKey('autoPlay') && data['autoPlay'] is! bool)) {
          throw const FormatException('Invalid audio preferences');
        }
        volume = level.toDouble();
        muted = data['muted'] as bool;
        autoPlay = data['autoPlay'] as bool? ?? false;
      }
      error = null;
    } catch (_) {
      error = '音声設定を読み込めませんでした。初期設定を使用しています。';
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> setVolume(double value) async {
    if (!value.isFinite || value < 0 || value > 1) {
      throw ArgumentError.value(value);
    }
    await load();
    volume = value;
    notifyListeners();
    await save();
  }

  Future<void> setMuted(bool value) async {
    await load();
    muted = value;
    notifyListeners();
    await save();
  }

  Future<void> setAutoPlay(bool value) async {
    await load();
    autoPlay = value;
    notifyListeners();
    await save();
  }

  Future<void> save() {
    final payload = jsonEncode({
      'version': 1,
      'volume': volume,
      'muted': muted,
      'autoPlay': autoPlay,
    });
    // Capture every payload and serialize writes; the last slider change wins.
    return _writes = _writes.then((_) async {
      try {
        await _store.write(payload);
        error = null;
      } catch (_) {
        error = '音声設定を保存できませんでした。この端末では次回起動時に戻る場合があります。';
      }
      notifyListeners();
    });
  }
}

/// One binding per real audio player. Applies preferences before first playback,
/// follows live changes, and removes its listener before the player is disposed.
class AudioPreferenceBinding {
  AudioPreferenceBinding(
    this.preferences,
    this.apply, {
    required this.onFailure,
  }) {
    preferences.addListener(_changed);
  }
  final AudioPreferences preferences;
  final Future<void> Function(double) apply;
  final Future<void> Function() onFailure;
  bool _disposed = false;
  Future<void> _pending = Future.value();
  Future<void> synchronize() async {
    await preferences.load();
    final volume = preferences.effectiveVolume;
    if (_disposed) return;
    final next = _pending.catchError((Object _) {}).then((_) async {
      if (!_disposed) await apply(volume);
    });
    _pending = next;
    return next;
  }

  void _changed() {
    unawaited(
      synchronize().catchError((Object _) async {
        if (!_disposed) {
          try {
            await onFailure();
          } catch (_) {}
        }
      }),
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    preferences.removeListener(_changed);
    try {
      await _pending;
    } catch (_) {}
  }
}
