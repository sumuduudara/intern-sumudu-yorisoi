import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Subtle code-native light/petal layers; driven by the room's paused clock.
class CatRoomEffects extends CustomPainter {
  const CatRoomEffects(this.seconds, {this.enabled = true});
  final double seconds;
  final bool enabled;
  // Measured bulb centers in the complete 1024×1536 original PNG.
  static const artworkSize = Size(1024, 1536);
  static const bulbs = [
    Offset(25, 203),
    Offset(156, 192),
    Offset(238, 164),
    Offset(295, 128),
    Offset(345, 86),
    Offset(386, 38),
    Offset(406, 10),
    Offset(424, 47),
    Offset(446, 80),
    Offset(482, 107),
    Offset(522, 112),
    Offset(555, 102),
  ];
  static Offset bulbCenter(int index, Size viewport) {
    final fit = applyBoxFit(BoxFit.cover, artworkSize, viewport);
    final source = Alignment.center.inscribe(
      fit.source,
      Offset.zero & artworkSize,
    );
    final dest = Alignment.center.inscribe(
      fit.destination,
      Offset.zero & viewport,
    );
    final p = bulbs[index];
    return dest.topLeft +
        Offset(
          (p.dx - source.left) * dest.width / source.width,
          (p.dy - source.top) * dest.height / source.height,
        );
  }

  // Original pastel fairy-light palette, with continuous fades rather than
  // abrupt color changes. Geometry still comes from the actual painted bulbs.
  static const lightColors = [
    Color(0xFFFF77AB),
    Color(0xFF80CFFF),
    Color(0xFFFFD65C),
    Color(0xFFC59AFF),
    Color(0xFF9CE5B0),
  ];
  static Color lightColorAt(int bulb, double seconds) {
    final phase = seconds / 12 + bulb;
    final index = phase.floor() % lightColors.length;
    final t = phase - phase.floor();
    return Color.lerp(
      lightColors[index],
      lightColors[(index + 1) % lightColors.length],
      t * t * (3 - 2 * t),
    )!;
  }

  static double lightOpacityAt(int bulb, double seconds) {
    final period = [6.0, 7.5, 10.0, 12.0][bulb % 4];
    final t = (seconds / period + bulb * .273) % 1;
    double smooth(double x) => x * x * (3 - 2 * x);
    if (t < .23) return .65 * smooth(t / .23);
    if (t < .38) return .65;
    if (t < .68) return .65 * (1 - smooth((t - .38) / .30));
    return 0; // A genuine dark interval, not a positive minimum opacity.
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!enabled) return;
    final scale = math.max(
      size.width / artworkSize.width,
      size.height / artworkSize.height,
    );
    for (var i = 0; i < bulbs.length; i++) {
      final center = bulbCenter(i, size);
      final glow = lightOpacityAt(i, seconds);
      final radius = 12 * scale;
      final color = lightColorAt(i, seconds);
      // The PNG already contains bright bulb cores. Dim only each lens as it
      // switches off; removing the animated halo alone would leave it lit.
      final dim = 1 - glow / .65;
      final lens = Rect.fromCircle(center: center, radius: radius * 1.25);
      canvas.drawCircle(
        center,
        radius * 1.25,
        Paint()
          ..blendMode = BlendMode.multiply
          ..shader = RadialGradient(
            colors: [
              const Color(0xFF9D8980).withValues(alpha: .82 * dim),
              const Color(0xFFC7B5A2).withValues(alpha: .65 * dim),
              const Color(0x00C7B5A2),
            ],
            stops: const [0, .65, 1],
          ).createShader(lens),
      );
      if (glow == 0) continue;
      canvas.drawCircle(
        center,
        radius * 2.6,
        Paint()
          ..color = color.withValues(alpha: glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * scale),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Color.lerp(
            color,
            const Color(0xFFFFF5D2),
            .35,
          )!.withValues(alpha: glow * .8),
      );
    }
    for (var i = 0; i < 4; i++) {
      final t = (seconds / [20, 30, 60, 30][i] + i * .24) % 1;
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

/// Contact follows the four actual paw soles in the unchanged 573×752 portrait.
/// In particular, the body is left of the PNG center because the tail extends right.
class CatSeatedContactShadow extends CustomPainter {
  const CatSeatedContactShadow();
  static const pawSoles = [
    Offset(194, 747),
    Offset(285, 748),
    Offset(100, 727),
    Offset(364, 725),
  ];
  static Offset contactAt(int paw, Size size) => Offset(
    pawSoles[paw].dx / 573 * size.width,
    pawSoles[paw].dy / 752 * size.height + .6,
  );
  @override
  void paint(Canvas canvas, Size size) {
    const earth = Color(0xFF8E7465);
    final center = (contactAt(0, size) + contactAt(1, size)) / 2;
    canvas.drawOval(
      Rect.fromCenter(center: center, width: size.width * .48, height: 5),
      Paint()
        ..color = earth.withValues(alpha: .065)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    for (var paw = 0; paw < pawSoles.length; paw++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: contactAt(paw, size),
          width: size.width * (paw < 2 ? .14 : .11),
          height: paw < 2 ? 2.8 : 2.2,
        ),
        Paint()
          ..color = earth.withValues(alpha: paw < 2 ? .17 : .11)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
    }
  }

  @override
  bool shouldRepaint(CatSeatedContactShadow old) => false;
}
