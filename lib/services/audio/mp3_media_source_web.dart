import 'dart:js_interop';
import 'dart:typed_data';

import 'mp3_media_source.dart';

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSUint8Array> parts, _Options options);
}

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({JSString type});
}

@JS('URL.createObjectURL')
external JSString _createObjectUrl(_Blob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(JSString url);

Future<Mp3MediaSource> create(Uint8List bytes) async {
  final url = _createObjectUrl(
    _Blob([bytes.toJS].toJS, _Options(type: 'audio/mpeg'.toJS)),
  );
  return Mp3MediaSource(
    Uri.parse(url.toDart),
    () async => _revokeObjectUrl(url),
  );
}
