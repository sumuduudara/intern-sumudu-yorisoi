import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'original_cloud_layers.dart';
import 'rabbit_garden_life.dart';

const rabbitGardenAsset = 'assets/images/story_list/rabbit_room_background.png';

/// Original cloud cutouts drift rigidly above a reconstructed sky.
/// Only the original flowers and grass use a subtle, root-anchored mesh.
class RabbitGardenBackground extends StatefulWidget {
  const RabbitGardenBackground({super.key});

  @override
  State<RabbitGardenBackground> createState() => _RabbitGardenBackgroundState();
}

class _RabbitGardenBackgroundState extends State<RabbitGardenBackground> {
  ui.Image? _image;
  OriginalCloudLayers? _clouds;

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
    OriginalCloudLayers? clouds;
    try {
      clouds = await OriginalCloudLayers.load('rabbit', image);
    } catch (_) {
      /* Exact static original is the safe fallback. */
    }
    if (!mounted) {
      image.dispose();
      clouds?.dispose();
      return;
    }
    setState(() {
      _image = image;
      _clouds = clouds;
    });
  }

  @override
  void dispose() {
    _clouds?.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return Image.asset(rabbitGardenAsset, fit: BoxFit.cover);
    return _RabbitWind(
      builder: (progress) => CustomPaint(
        painter: RabbitGardenBackgroundPainter(
          image,
          progress,
          clouds: _clouds,
        ),
      ),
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
  const RabbitGardenBackgroundPainter(this.image, this.progress, {this.clouds});
  final OriginalCloudLayers? clouds;
  final ui.Image image;
  final double progress;

  static double _smooth(double t) {
    final v = t.clamp(0.0, 1.0);
    return v * v * (3 - 2 * v);
  }

  /// Normalized artwork coordinates; roots and the room boundary stay fixed.
  static Offset pointAt(Offset p, double progress) {
    if (p.dy < .3) return p; // No flower mesh influence in the sky.
    final phase = progress * math.pi * 2;
    final edge = math.sin(p.dx * math.pi);
    var dx = 0.0; // Clouds translate rigidly in separate original-art layers.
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
    final grass = _smooth((p.dy - .76) / .11) * _smooth((.98 - p.dy) / .04);
    final meadow =
        math.exp(-math.pow((p.dx - .12) / .17, 2)) +
        math.exp(-math.pow((p.dx - .9) / .17, 2));
    dx +=
        .0018 *
        (math.sin(phase * 7 + p.dx * 8) - math.sin(p.dx * 8)) *
        grass *
        meadow *
        edge;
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
          clouds?.textureAt(image, progress) ?? image,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
        ),
    );
    clouds?.paint(canvas, progress);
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
  void paint(Canvas canvas, Size size) =>
      RabbitGardenLifePainter(progress).paint(canvas, size);

  @override
  bool shouldRepaint(RabbitGardenPainter old) => old.progress != progress;
}
