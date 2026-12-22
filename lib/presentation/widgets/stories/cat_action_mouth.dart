import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../development/speech_envelope.dart';

/// Calibrated small facial region, using the same source-fur technique as the
/// approved seated prototype. Gait/head/body pixels remain the supplied PNG.
class CatActionMouthPainter extends CustomPainter {
  const CatActionMouthPainter(this.source, this.mouth, this.center);
  final ui.Image source;
  final MouthState mouth;
  final Offset center;
  @override
  void paint(Canvas canvas, Size size) {
    if (mouth == MouthState.closed) return;
    canvas.save();
    canvas.scale(size.width / source.width, size.height / source.height);
    final cover = Rect.fromCenter(center: center, width: 12, height: 8);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(cover, const Radius.circular(3)));
    canvas.drawImageRect(
      source,
      cover.shift(const Offset(0, 9)),
      cover,
      Paint(),
    );
    canvas.restore();
    final opening = Rect.fromCenter(
      center: center,
      width: 5.5,
      height: mouth == MouthState.open ? 5 : 2.5,
    );
    canvas.drawOval(opening, Paint()..color = const Color(0xFF785345));
    canvas.drawOval(
      Rect.fromCenter(
        center: opening.center + const Offset(0, 1),
        width: 3.5,
        height: 1.5,
      ),
      Paint()..color = const Color(0xFFDCA09D),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CatActionMouthPainter old) =>
      old.source != source || old.mouth != mouth || old.center != center;
}
