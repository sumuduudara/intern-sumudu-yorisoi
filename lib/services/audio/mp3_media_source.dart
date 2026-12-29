import 'dart:typed_data';

import 'mp3_media_source_native.dart'
    if (dart.library.js_interop) 'mp3_media_source_web.dart'
    as platform;

/// A session-only URI understood by just_audio.
class Mp3MediaSource {
  const Mp3MediaSource(this.uri, this.release);
  final Uri uri;
  final Future<void> Function() release;

  static Future<Mp3MediaSource> create(Uint8List bytes) =>
      platform.create(bytes);
}
