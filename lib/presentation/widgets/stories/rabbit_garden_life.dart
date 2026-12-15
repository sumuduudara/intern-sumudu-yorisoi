import 'dart:math' as math;

import 'package:flutter/material.dart';

class GardenBirdPose {
  const GardenBirdPose(
    this.position,
    this.wing,
    this.opacity,
    this.right,
    this.scale,
    this.bank,
  );
  final Offset position;
  final double wing, opacity, scale, bank;
  final bool right;
}

/// Three occasional visitors. Each starts/ends outside the frame; no on-screen wrap.
GardenBirdPose gardenBirdAt(int bird, double progress) {
  const starts = [1.0, 4.0, 31.0], durations = [21.0, 20.0, 24.0];
  final age = (progress * 60 - starts[bird] + 60) % 60;
  final u = (age / durations[bird]).clamp(0.0, 1.0);
  final active = age <= durations[bird];
  final right = bird != 2;
  final fade = active
      ? math.min(1.0, math.min(u / .09, (1 - u) / .09)).clamp(0.0, 1.0)
      : 0.0;
  return GardenBirdPose(
    Offset(
      right ? -.12 + 1.24 * u : 1.12 - 1.24 * u,
      [.235, .285, .25][bird] -
          .028 * math.sin(math.pi * u) +
          .004 * math.sin(4 * math.pi * u + bird),
    ),
    math.sin(age * math.pi * 2 * [2.0, 2.2, 1.8][bird] + bird * .8),
    fade,
    right,
    [1.28, 1.12, .98][bird],
    .07 * math.sin(math.pi * 2 * u),
  );
}

class RabbitGardenLifePainter extends CustomPainter {
  const RabbitGardenLifePainter(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _sunlight(canvas, size);
    // Sparse petals fade in/out; the original painted flowers remain unchanged.
    for (var i = 0; i < 5; i++) {
      final age = (progress * 60 - [2, 15, 29, 40, 51][i] + 60) % 60;
      final t = age / [17, 15, 18, 16, 17][i];
      if (t >= 1) continue;
      final fade = math.sin(math.pi * t);
      final center = Offset(
        size.width * (.08 + i * .17 + .07 * math.sin(math.pi * t)),
        size.height * (.13 + t * .79),
      );
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i + t * math.pi);
      canvas.drawPath(
        Path()
          ..moveTo(-2.5, 0)
          ..quadraticBezierTo(-2, -4, 3.5, -1.5)
          ..quadraticBezierTo(4, 2, -2.5, 0),
        Paint()..color = const Color(0xFFF0B8C6).withValues(alpha: .48 * fade),
      );
      canvas.restore();
    }
    for (var i = 0; i < 3; i++) {
      final bird = gardenBirdAt(i, progress);
      if (bird.opacity == 0) continue;
      canvas.save();
      canvas.translate(
        bird.position.dx * size.width,
        bird.position.dy * size.height,
      );
      canvas.scale(
        (bird.right ? 1 : -1) * bird.scale * size.width / 390,
        bird.scale * size.width / 390,
      );
      canvas.rotate(bird.bank);
      final ink = const Color(0xFF7F788C).withValues(alpha: .72 * bird.opacity);
      final feather = Color.lerp(
        const Color(0xFFB8C9DC),
        const Color(0xFFE9D6CA),
        i / 2,
      )!.withValues(alpha: .9 * bird.opacity);
      final lift = bird.wing * 5;
      canvas.drawPath(
        Path()
          ..moveTo(-1, -1)
          ..cubicTo(-3, -4 - lift, -7, -4 - lift, -8, -1 - lift)
          ..quadraticBezierTo(-4, 1, 1, 0),
        Paint()
          ..color = feather
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .25),
      );
      canvas.drawPath(
        Path()
          ..moveTo(-4, 0)
          ..lineTo(-8, -2)
          ..lineTo(-7, 1)
          ..lineTo(-8, 3)
          ..close(),
        Paint()..color = ink,
      );
      canvas.drawOval(
        const Rect.fromLTWH(-4, -2, 9, 5),
        Paint()..color = feather,
      );
      canvas.drawCircle(const Offset(4, -1), 2.2, Paint()..color = feather);
      canvas.drawPath(
        Path()
          ..moveTo(5.8, -1.1)
          ..lineTo(8, -.4)
          ..lineTo(5.7, .3)
          ..close(),
        Paint()
          ..color = const Color(0xFFD9AD87).withValues(alpha: bird.opacity),
      );
      canvas.drawCircle(const Offset(4.9, -1.5), .42, Paint()..color = ink);
      canvas.drawPath(
        Path()
          ..moveTo(-1, -1)
          ..cubicTo(-2, -3 - lift, -5, -5 - lift, -7, -3 - lift)
          ..quadraticBezierTo(-4, .4, 1, 1),
        Paint()..color = Color.lerp(feather, ink, .13)!,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  void _sunlight(Canvas canvas, Size size) {
    final phase = progress * 2 * math.pi;
    for (var beam = 0; beam < 3; beam++) {
      final length = size.height * .62,
          width = size.width * (.055 + beam * .01);
      canvas.save();
      canvas.translate(size.width * (.88 + beam * .04), -size.height * .03);
      canvas.rotate(.3 + beam * .1 + .018 * math.sin(phase * 2));
      final alpha = .036 + .009 * math.sin(phase * 2 + beam);
      canvas.drawPath(
        Path()
          ..moveTo(-3, 0)
          ..lineTo(3, 0)
          ..lineTo(width, length)
          ..lineTo(-width, length)
          ..close(),
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFFFFF3D3).withValues(alpha: 0),
              const Color(0xFFFFF3D3).withValues(alpha: alpha),
              const Color(0xFFFFF3D3).withValues(alpha: 0),
            ],
            stops: const [0, .3, 1],
          ).createShader(Rect.fromLTRB(-width, 0, width, length)),
      );
      for (var i = 0; i < 3; i++) {
        final t = (progress * 2 + i / 3 + beam * .17) % 1,
            fade = math.sin(
              math.pi * ((progress * 2 + i / 3 + beam * .17) % 1),
            );
        final point = Offset(
          width * .4 * math.sin(i + phase),
          length * (.12 + t * .76),
        );
        canvas.drawCircle(
          point,
          2.2,
          Paint()
            ..color = const Color(0xFFFFDF9B).withValues(alpha: .16 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
        );
        canvas.drawCircle(
          point,
          .7,
          Paint()
            ..color = const Color(0xFFFFE8B4).withValues(alpha: .38 * fade),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(RabbitGardenLifePainter old) => old.progress != progress;
}
