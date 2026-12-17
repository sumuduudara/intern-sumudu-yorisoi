import 'dart:js_interop';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url);

extension type _Response(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSString> text();
}

Future<String> fetchLocalStoryAudioManifest() =>
    fetchLocalStoryEnvelope(Uri.parse('http://127.0.0.1:8895/manifest.json'));

Future<String> fetchLocalStoryEnvelope(Uri uri) async {
  if (uri.scheme != 'http' || uri.host != '127.0.0.1' || uri.port != 8895) {
    throw const FormatException('Local audio only.');
  }
  final response = await _fetch(uri.toString().toJS).toDart;
  if (!response.ok) throw const FormatException('Local manifest unavailable.');
  final text = (await response.text().toDart).toDart;
  if (text.length > 1000000) throw const FormatException('Manifest too large.');
  return text;
}
