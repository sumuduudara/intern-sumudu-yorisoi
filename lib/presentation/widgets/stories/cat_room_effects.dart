import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Subtle code-native light/petal layers; driven by the room's paused clock.
class CatRoomEffects extends CustomPainter {
  const CatRoomEffects(this.seconds, {this.enabled = true});
  final double seconds;
  final bool enabled;
  @override
  void paint(Canvas canvas, Size size) {
    if (!enabled) return;
    const bulbs = [
      Offset(31, 273),
      Offset(110, 263),
      Offset(175, 237),
      Offset(233, 192),
      Offset(283, 135),
      Offset(319, 75),
      Offset(354, 27),
      Offset(327, 147),
      Offset(384, 144),
      Offset(452, 109),
    ];

    const colors = [
      Color(0xFFFF77AB),
      Color(0xFF80CFFF),
      Color(0xFFFFD65C),
      Color(0xFFC59AFF),
      Color(0xFF9CE5B0),
    ];

    for (var i = 0; i < bulbs.length; i++) {
      final p = bulbs[i];
      final center = Offset(p.dx / 941 * size.width, p.dy / 1000 * size.height);

      final phase = seconds * 1.4 + i * 1.2;
      final glow = (1 + math.sin(phase)) / 2;
      final index = ((seconds / 5).floor() + i) % colors.length;
      final color = colors[index];
      final radius = size.width * .012;

      canvas.drawCircle(
        center,
        radius * 2.6,
        Paint()
          ..color = color.withValues(alpha: glow * .55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );

      canvas.drawCircle(
        center,
        radius,
        Paint()..color = color.withValues(alpha: glow * .85),
      );
    }
    for (var i = 0; i < 4; i++) {
      final t = (seconds / (22 + i * 3) + i * .24) % 1;
      final x =
          size.width * (.25 + i * .14) + math.sin(t * math.pi * 3 + i) * 12;
      final y = size.height * (.17 + t * .57);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * math.pi * 2 + i);
      canvas.drawPath(
        Path()
          ..moveTo(-3, 0)
          ..quadraticBezierTo(-2, -6, 4, -2)
          ..quadraticBezierTo(6, 3, -3, 0),
        Paint()
          ..color = Color.fromRGBO(231, 195, 186, .18 * math.sin(t * math.pi)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(CatRoomEffects old) =>
      old.seconds != seconds || old.enabled != enabled;
}

class CatContactShadow extends CustomPainter {
  const CatContactShadow(this.airborne);
  final bool airborne;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: size.width * .88,
        height: size.height * .66,
      ),
      Paint()
        ..color = Color.fromRGBO(111, 82, 67, airborne ? .035 : .085)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  @override
  bool shouldRepaint(CatContactShadow old) => old.airborne != airborne;
}
