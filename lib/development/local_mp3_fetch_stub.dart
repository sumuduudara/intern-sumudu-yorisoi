import 'dart:typed_data';

Future<Uint8List> fetchReviewFile(String path, int limit) =>
    Future.error(UnsupportedError('Local review is available on Chrome only.'));
