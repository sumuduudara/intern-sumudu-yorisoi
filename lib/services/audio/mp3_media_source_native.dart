import 'dart:io';
import 'dart:typed_data';

import 'mp3_media_source.dart';

Future<Mp3MediaSource> create(Uint8List bytes) async {
  final directory = await Directory.systemTemp.createTemp('yorisoi-radio-');
  Future<void> release() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  try {
    final file = File('${directory.path}${Platform.pathSeparator}story.mp3');
    await file.writeAsBytes(bytes, flush: true);
    return Mp3MediaSource(file.uri, release);
  } catch (_) {
    await release();
    rethrow;
  }
}
