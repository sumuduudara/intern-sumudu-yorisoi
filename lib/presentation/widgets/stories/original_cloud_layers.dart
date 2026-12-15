import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A rigid translation: the cloud's shape, scale, RGB pixels and height stay fixed.
/// Edge-attached crops only move outward, so a cut image edge is never exposed.
class OriginalCloudMotion {
  const OriginalCloudMotion(this.amplitude, this.turns, this.edge);
  final double amplitude;
  final int turns;
  final String edge;
  double offsetAt(double progress) {
    final phase = progress * 2 * math.pi * turns;
    return switch (edge) {
      'left' => -amplitude * (1 - math.cos(phase)) / 2,
      'right' => amplitude * (1 - math.cos(phase)) / 2,
      _ => amplitude * math.sin(phase),
    };
  }
}

class OriginalCloudStamp {
  const OriginalCloudStamp(this.image, this.bounds, this.motion);
  final ui.Image image;
  final Rect bounds;
  final OriginalCloudMotion motion;
}

/// Cached layers derived from the bundled originals, never regenerated at runtime.
class OriginalCloudLayers {
  OriginalCloudLayers(
    this.background,
    this.clouds,
    this.foreground,
    this.foregroundBounds,
  );
  final ui.Image background;
  final List<OriginalCloudStamp> clouds;
  final ui.Image? foreground;
  final Rect? foregroundBounds;

  static Future<OriginalCloudLayers> load(String room, ui.Image source) async {
    final folder = 'assets/images/story_list/room_clouds/$room/';
    final data = jsonDecode(
      await rootBundle.loadString('${folder}manifest.json', cache: false),
    );
    if (data['schemaVersion'] != 'yorisoi-original-cloud-layers-v1' ||
        data['room'] != room ||
        data['size'][0] != source.width ||
        data['size'][1] != source.height) {
      throw const FormatException('Original cloud metadata mismatch.');
    }
    final original = await rootBundle.load(data['sourceAsset'] as String);
    if (sha256.convert(original.buffer.asUint8List()).toString() !=
        data['sourceSha256']) {
      throw const FormatException('Original cloud artwork changed.');
    }
    final allocated = <ui.Image>[];
    Future<ui.Image> decode(String name, String hash) async {
      final bytes = await rootBundle.load('$folder$name');
      if (sha256.convert(bytes.buffer.asUint8List()).toString() != hash) {
        throw const FormatException('Cloud layer checksum mismatch.');
      }
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      allocated.add(image);
      return image;
    }

    Rect bounds(dynamic list) => Rect.fromLTRB(
      (list[0] as num).toDouble(),
      (list[1] as num).toDouble(),
      (list[2] as num).toDouble(),
      (list[3] as num).toDouble(),
    );
    try {
      final sky = await decode(
        data['background'] as String,
        data['backgroundSha256'] as String,
      );
      final stamps = <OriginalCloudStamp>[];
      for (final item in data['clouds']) {
        stamps.add(
          OriginalCloudStamp(
            await decode(item['file'] as String, item['sha256'] as String),
            bounds(item['bounds']),
            OriginalCloudMotion(
              (item['amplitude'] as num).toDouble(),
              item['turns'] as int,
              item['edge'] as String,
            ),
          ),
        );
      }
      final front = data['foreground'];
      return OriginalCloudLayers(
        sky,
        List.unmodifiable(stamps),
        front == null
            ? null
            : await decode(front['file'] as String, front['sha256'] as String),
        front == null ? null : bounds(front['bounds']),
      );
    } catch (_) {
      for (final image in allocated) {
        image.dispose();
      }
      rethrow;
    }
  }

  void paint(Canvas canvas, double progress) {
    if (progress == 0) {
      return;
    } // Reduced motion uses the complete original instead.
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final cloud in clouds) {
      canvas.drawImage(
        cloud.image,
        cloud.bounds.topLeft + Offset(cloud.motion.offsetAt(progress), 0),
        paint,
      );
    }
    if (foreground != null) {
      canvas.drawImage(foreground!, foregroundBounds!.topLeft, paint);
    }
  }

  ui.Image textureAt(ui.Image source, double progress) =>
      progress == 0 ? source : background;
  void dispose() {
    background.dispose();
    for (final cloud in clouds) {
      cloud.image.dispose();
    }
    foreground?.dispose();
  }
}
