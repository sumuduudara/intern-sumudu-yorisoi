import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const rabbitGardenAsset = 'assets/images/story_list/rabbit_room_background.png';

/// Animate the actual watercolor clouds/flowers in the existing RGB artwork.
/// A continuous mesh has no separately cropped rectangles or duplicate clouds.
class RabbitGardenBackground extends StatefulWidget {
  const RabbitGardenBackground({super.key});

  @override
  State<RabbitGardenBackground> createState() => _RabbitGardenBackgroundState();
}

class _RabbitGardenBackgroundState extends State<RabbitGardenBackground> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes = await rootBundle.load(rabbitGardenAsset);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    if (!mounted) {
      image.dispose();
      return;
    }
    setState(() => _image = image);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return Image.asset(rabbitGardenAsset, fit: BoxFit.cover);
    return _RabbitWind(
      builder: (progress) =>
          CustomPaint(painter: RabbitGardenBackgroundPainter(image, progress)),
    );
  }
}

class RabbitRoomEffects extends StatelessWidget {
  const RabbitRoomEffects({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: _RabbitWind(
      builder: (progress) =>
          CustomPaint(painter: RabbitGardenPainter(progress)),
    ),
  );
}

class _RabbitWind extends StatefulWidget {
  const _RabbitWind({required this.builder});
  final Widget Function(double progress) builder;

  @override
  State<_RabbitWind> createState() => _RabbitWindState();
}

class _RabbitWindState extends State<_RabbitWind>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _updateClock();

  void _updateClock() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final visible = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!visible ||
        !TickerMode.valuesOf(context).enabled ||
        MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedBuilder(
      animation: _clock,
      builder: (context, _) => widget.builder(
        MediaQuery.disableAnimationsOf(context) ? 0 : _clock.value,
      ),
    ),
  );
}

class RabbitGardenBackgroundPainter extends CustomPainter {
  const RabbitGardenBackgroundPainter(this.image, this.progress);
  final ui.Image image;
  final double progress;

  static double _smooth(double t) {
    final v = t.clamp(0.0, 1.0);
    return v * v * (3 - 2 * v);
  }

  /// Normalized artwork coordinates; roots and the room boundary stay fixed.
  static Offset pointAt(Offset p, double progress) {
    final phase = progress * math.pi * 2;
    final edge = math.sin(p.dx * math.pi);
    final sky = _smooth((.32 - p.dy) / .16);
    var dx = .04 * math.sin(phase * 2) * sky * edge;
    var dy = 0.0;
    const roots = [
      Offset(.12, .97),
      Offset(.92, .91),
      Offset(.32, .45),
      Offset(.65, .46),
    ];
    for (var i = 0; i < roots.length; i++) {
      final root = roots[i];
      final x = (p.dx - root.dx) / .13;
      final y = (p.dy - (root.dy - .065)) / .09;
      final area = math.exp(-x * x * 2 - y * y * 2);
      final stem = _smooth((root.dy - p.dy) / .07);
      final sway = math.sin(phase * 10 + i) - math.sin(i.toDouble());
      dx += .008 * sway * area * stem * edge;
      dy += .001 * sway * area * stem;
    }
    return p + Offset(dx, dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final native = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, native, size);
    final source = Alignment.center.inscribe(
      fitted.source,
      Offset.zero & native,
    );
    final destination = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    const columns = 40;
    const rows = 80;
    final positions = Float32List((columns + 1) * (rows + 1) * 2);
    final texture = Float32List(positions.length);
    final indices = <int>[];
    for (var y = 0; y <= rows; y++) {
      for (var x = 0; x <= columns; x++) {
        final i = (y * (columns + 1) + x) * 2;
        final p = Offset(x / columns, y / rows);
        final moved = pointAt(p, progress);
        positions[i] = moved.dx * native.width;
        positions[i + 1] = moved.dy * native.height;
        texture[i] = p.dx * native.width;
        texture[i + 1] = p.dy * native.height;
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
    canvas.clipRect(Offset.zero & size);
    canvas.translate(destination.left, destination.top);
    canvas.scale(
      destination.width / source.width,
      destination.height / source.height,
    );
    canvas.translate(-source.left, -source.top);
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
  bool shouldRepaint(RabbitGardenBackgroundPainter old) =>
      old.image != image || old.progress != progress;
}

class RabbitGardenPainter extends CustomPainter {
  const RabbitGardenPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Flower petals floating in the wind.
    for (int i = 0; i < 12; i++) {
      final t = (progress * 3 + i / 12) % 1;
      final x = size.width * ((i * .173 + t * .35) % 1);
      final y = size.height * (-.05 + t * 1.1);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * math.pi * 4 + i);

      final petal = Path()
        ..moveTo(-4, 0)
        ..quadraticBezierTo(0, -7, 6, -3)
        ..quadraticBezierTo(7, 4, -4, 0)
        ..close();

      canvas.drawPath(petal, Paint()..color = const Color(0xDDF3AAB9));

      canvas.restore();
    }
    // Gentle butterflies.
    for (int i = 0; i < 2; i++) {
      final t = progress * math.pi * 6 + i * math.pi;
      final x = size.width * (.5 + .35 * math.sin(t));
      final y = size.height * (.36 + .10 * math.sin(t * 2 + i));
      final flap = .35 + .65 * math.sin(t * 16).abs();

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(.25 * math.cos(t));

      final wings = Paint()
        ..color = i == 0 ? const Color(0xE6F5C77A) : const Color(0xE6EBA7C2);

      for (final side in [-1, 1]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(side * 5 * flap, -3),
            width: 10 * flap,
            height: 12,
          ),
          wings,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(side * 4 * flap, 4),
            width: 7 * flap,
            height: 8,
          ),
          wings,
        );
      }

      canvas.drawLine(
        const Offset(0, -6),
        const Offset(0, 7),
        Paint()
          ..color = const Color(0xFF9B795E)
          ..strokeWidth = 1.4,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RabbitGardenPainter old) => old.progress != progress;
}
