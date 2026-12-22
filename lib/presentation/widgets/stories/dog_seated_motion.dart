import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Motion references: the supplied seated Dog sheet, never full-body swaps.
/// All coordinates refer to the untouched 130 x 150 original pet_dog.png.
abstract final class DogSeatedMotion {
  static const neck = Offset(64, 83);

  static double _ease(double value) {
    final t = value.clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static double headAngle(double time) =>
      (10 * math.pi / 180) * math.sin(time * math.pi / 3);
  static Offset headShift(double time) => Offset(
    .3 * math.sin(time * math.pi / 3),
    -.25 * math.sin(time * math.pi * 2 / 3),
  );

  static void transformHead(Canvas canvas, double time) {
    final shift = headShift(time);
    canvas.translate(neck.dx + shift.dx, neck.dy + shift.dy);
    canvas.rotate(headAngle(time));
    canvas.translate(-neck.dx, -neck.dy);
  }

  static Offset pointAt(Offset point, double time) {
    final phase = time * math.pi / 3;
    var p = point;
    void hinge(Offset root, double angle, double weight) {
      final d = point - root;
      p +=
          (Offset(
                d.dx * math.cos(angle) - d.dy * math.sin(angle),
                d.dx * math.sin(angle) + d.dy * math.cos(angle),
              ) -
              d) *
          weight;
    }

    // Independent floppy ears. Weights vanish at the attachment and inner
    // cheek, preserving a connected silhouette and original face proportions.
    hinge(
      const Offset(29, 22),
      .10 * math.sin(phase * 2),
      _ease((34 - point.dx) / 12) *
          _ease((point.dy - 16) / 18) *
          _ease((73 - point.dy) / 8),
    );
    hinge(
      const Offset(101, 22),
      -.085 * math.sin(phase * 2) - .065 * math.sin(phase),
      _ease((point.dx - 96) / 12) *
          _ease((point.dy - 16) / 18) *
          _ease((74 - point.dy) / 8),
    );
    // Only the existing tail moves; seated hips/paws remain fixed.
    hinge(
      const Offset(105, 126),
      .11 * math.sin(phase * 3),
      _ease((point.dx - 103) / 12) *
          _ease((136 - point.dy) / 12) *
          _ease((point.dy - 80) / 7),
    );
    final d = p - neck;
    final a = headAngle(time);
    final head =
        Offset(
          d.dx * math.cos(a) - d.dy * math.sin(a),
          d.dx * math.sin(a) + d.dy * math.cos(a),
        ) +
        neck +
        headShift(time);
    // Whole face, including every mouth/eye patch, receives one rigid motion.
    // Only the small neck area blends back into the stationary seated torso.
    // Broad isolation below the right ear preserves the existing tail wag
    // without folding the transparent neck/tail mesh at larger head angles.
    final tailIsolation =
        _ease((point.dx - 103) / 12) * _ease((point.dy - 56) / 32);
    return Offset.lerp(
      p,
      head,
      _ease((108 - point.dy) / 28) * (1 - tailIsolation),
    )!;
  }
}

class DogSeatedPainter extends CustomPainter {
  const DogSeatedPainter(this.image, this.time);
  final ui.Image image;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    const columns = 65, rows = 75;
    final positions = Float32List((columns + 1) * (rows + 1) * 2);
    final texture = Float32List(positions.length);
    final indices = <int>[];
    for (var y = 0; y <= rows; y++) {
      for (var x = 0; x <= columns; x++) {
        final i = (y * (columns + 1) + x) * 2;
        final p = Offset(x * 2.0, y * 2.0);
        final moved = DogSeatedMotion.pointAt(p, time);
        positions[i] = moved.dx;
        positions[i + 1] = moved.dy;
        texture[i] = p.dx;
        texture[i + 1] = p.dy;
        if (x < columns && y < rows) {
          final a = y * (columns + 1) + x;
          indices.addAll([
            a,
            a + 1,
            a + columns + 1,
            a + 1,
            a + columns + 2,
            a + columns + 1,
          ]);
        }
      }
    }
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      textureCoordinates: texture,
      indices: Uint16List.fromList(indices),
    );
    canvas.save();
    canvas.scale(size.width / 130, size.height / 150);
    canvas.drawVertices(
      mesh,
      BlendMode.srcOver,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..shader = ImageShader(
          image,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
        ),
    );
    canvas.restore();
    mesh.dispose();
  }

  @override
  bool shouldRepaint(DogSeatedPainter old) =>
      old.image != image || old.time != time;
}
