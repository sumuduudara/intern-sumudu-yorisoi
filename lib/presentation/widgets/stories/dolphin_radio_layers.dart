import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const dolphinRadioBaseAsset = 'assets/images/pets/dolphin_radio_base.png';
const dolphinRadioLayerAssets = {
  'base': dolphinRadioBaseAsset,
  'half': 'assets/images/pets/dolphin_radio_half.png',
  'open': 'assets/images/pets/dolphin_radio_open.png',
  'leftEye': 'assets/images/pets/dolphin_radio_left_eye.png',
  'rightEye': 'assets/images/pets/dolphin_radio_right_eye.png',
  'lashes': 'assets/images/pets/dolphin_radio_lashes.png',
};

/// Cached raster layers exported from the exact user-approved preview recipe.
/// Only the Dolphin Pet Radio debug widget loads these; no runtime image edits.
class DolphinRadioLayers {
  DolphinRadioLayers._(this.images);
  final Map<String, ui.Image> images;
  bool _disposed = false;
  ui.Image operator [](String key) => images[key]!;

  static Future<DolphinRadioLayers> load() async {
    if (!kDebugMode) throw UnsupportedError('Debug Dolphin artwork only.');
    final images = <String, ui.Image>{};
    try {
      for (final entry in dolphinRadioLayerAssets.entries) {
        final bytes = await rootBundle.load(entry.value);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        try {
          final image = (await codec.getNextFrame()).image;
          images[entry.key] = image;
          if (image.width != 381 || image.height != 660) {
            throw const FormatException('Invalid approved Dolphin layer size.');
          }
        } finally {
          codec.dispose();
        }
      }
      return DolphinRadioLayers._(Map.unmodifiable(images));
    } catch (_) {
      for (final image in images.values) {
        image.dispose();
      }
      rethrow;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final image in images.values) {
      image.dispose();
    }
  }
}
