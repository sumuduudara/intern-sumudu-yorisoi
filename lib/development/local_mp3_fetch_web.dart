import 'dart:js_interop';
import 'dart:typed_data';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url, _Options options);

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({
    JSString redirect,
    JSString cache,
    JSString credentials,
  });
}

extension type _Response(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

Future<Uint8List> fetchReviewFile(String path, int limit) async {
  if (!RegExp(r'^[a-zA-Z0-9._/-]+$').hasMatch(path) ||
      path
          .split('/')
          .any(
            (segment) => segment.isEmpty || segment == '.' || segment == '..',
          )) {
    throw const FormatException('Invalid review file.');
  }
  final response = await _fetch(
    'http://127.0.0.1:8897/$path'.toJS,
    _Options(
      redirect: 'error'.toJS,
      cache: 'no-store'.toJS,
      credentials: 'omit'.toJS,
    ),
  ).toDart;
  if (!response.ok) throw const FormatException('Review file unavailable.');
  final buffer = (await response.arrayBuffer().toDart).toDart;
  if (buffer.lengthInBytes > limit) {
    throw const FormatException('Review file too large.');
  }
  return buffer.asUint8List();
}
