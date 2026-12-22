import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dolphin_radio_layers.dart';

/// Original approved artwork only. The upper portrait, mouth and eyelids remain
/// the existing DolphinSpeechPortrait widget with no facial transformation.
class DolphinOriginalBody extends StatefulWidget {
  const DolphinOriginalBody({super.key, required this.portrait});
  final Widget portrait;
  @override
  State<DolphinOriginalBody> createState() => _DolphinOriginalBodyState();
}

class _DolphinOriginalBodyState extends State<DolphinOriginalBody>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock;
  ui.Image? _base;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
  }

  Future<void> _load() async {
    _loading = true;
    try {
      final bytes = await rootBundle.load(dolphinRadioBaseAsset);
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _base = image);
      _sync();
    } catch (_) {
      // Full original portrait remains available on an optional asset failure.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();
  void _sync() {
    final state = WidgetsBinding.instance.lifecycleState;
    final active =
        kDebugMode &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (state == null || state == AppLifecycleState.resumed);
    if (active && !_loading) _load();
    if (active && _base != null && !_clock.isAnimating) _clock.repeat();
    if (!active) _clock.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    _base?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _base;
    if (!kDebugMode ||
        image == null ||
        MediaQuery.disableAnimationsOf(context)) {
      return widget.portrait;
    }
    return AnimatedBuilder(
      animation: _clock,
      child: widget.portrait,
      builder: (context, portrait) {
        final time = _clock.value * 6;
        final phase = time * math.pi / 3;
        return Transform.translate(
          offset: Offset(0, 2 * math.sin(phase)),
          child: Transform.rotate(
            angle: .012 * math.sin(phase),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  key: const Key('dolphin-original-body'),
                  painter: DolphinOriginalBodyPainter(image, time),
                ),
                ClipRect(clipper: const _OriginalHeadClip(), child: portrait!),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OriginalHeadClip extends CustomClipper<Rect> {
  const _OriginalHeadClip();
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, size.height * 280 / 660);
  @override
  bool shouldReclip(_OriginalHeadClip old) => false;
}

class DolphinOriginalBodyPainter extends CustomPainter {
  const DolphinOriginalBodyPainter(this.image, this.time);
  final ui.Image image;
  final double time;
  static double _ease(double value) {
    final t = value.clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static Offset pointAt(Offset p, double time) {
    if (p.dy <= 280) return p;
    final phase = time * math.pi / 3;
    var result = p;
    void hinge(Offset root, double angle, double weight) {
      final d = p - root;
      result +=
          (Offset(
                d.dx * math.cos(angle) - d.dy * math.sin(angle),
                d.dx * math.sin(angle) + d.dy * math.cos(angle),
              ) -
              d) *
          weight;
    }

    hinge(
      const Offset(110, 319),
      .10 * math.sin(phase),
      _ease((120 - p.dx) / 65) *
          _ease((p.dy - 280) / 38) *
          _ease((416 - p.dy) / 38),
    );
    hinge(
      const Offset(280, 315),
      -.08 * math.sin(phase),
      _ease((p.dx - 280) / 38) *
          _ease((p.dy - 280) / 35) *
          _ease((405 - p.dy) / 35),
    );
    hinge(
      const Offset(247, 500),
      .055 * math.sin(phase),
      _ease((p.dy - 435) / 85),
    );
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const cols = 38, rows = 66;
    final positions = Float32List((cols + 1) * (rows + 1) * 2),
        texture = Float32List((cols + 1) * (rows + 1) * 2);
    final indices = <int>[];
    for (var y = 0; y <= rows; y++) {
      for (var x = 0; x <= cols; x++) {
        final p = Offset(x / cols * 381, y / rows * 660),
            dest = pointAt(Offset(x / cols * 381, y / rows * 660), time);
        final i = (y * (cols + 1) + x) * 2;
        positions[i] = dest.dx;
        positions[i + 1] = dest.dy;
        texture[i] = p.dx;
        texture[i + 1] = p.dy;
        if (x < cols && y < rows) {
          final a = y * (cols + 1) + x;
          indices.addAll([
            a,
            a + 1,
            a + cols + 1,
            a + 1,
            a + cols + 2,
            a + cols + 1,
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
    canvas.scale(size.width / 381, size.height / 660);
    // Both sides of this join use the identical source pixels and coordinates.
    // The entire neck/face is pinned; no GIF crossfade or scarf seam remains.
    canvas.clipRect(
      const Rect.fromLTRB(-30, 280, 411, 690),
      doAntiAlias: false,
    );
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
  bool shouldRepaint(DolphinOriginalBodyPainter old) =>
      old.image != image || old.time != time;
}
