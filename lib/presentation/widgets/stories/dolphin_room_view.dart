import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'original_cloud_layers.dart';

const dolphinRoomBackgroundAsset =
    'assets/images/story_list/dolphin_room_background.png';
const dolphinRoomBlue = Color(0xFF91BADD);

class DolphinRoomBackdrop extends StatefulWidget {
  const DolphinRoomBackdrop({super.key});
  @override
  State<DolphinRoomBackdrop> createState() => _DolphinRoomBackdropState();
}

class _DolphinRoomBackdropState extends State<DolphinRoomBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock;
  ui.Image? _image;
  OriginalCloudLayers? _clouds;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await rootBundle.load(dolphinRoomBackgroundAsset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      OriginalCloudLayers? clouds;
      try {
        clouds = await OriginalCloudLayers.load('dolphin', image);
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
    } catch (_) {
      /* Static asset fallback keeps the audio/navigation usable. */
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
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        (state != null && state != AppLifecycleState.resumed)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    _clouds?.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: IgnorePointer(
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) {
          final image = _image;
          if (image == null) {
            return Image.asset(dolphinRoomBackgroundAsset, fit: BoxFit.cover);
          }
          return CustomPaint(
            painter: DolphinOceanPainter(
              image,
              MediaQuery.disableAnimationsOf(context) ? 0 : _clock.value,
              clouds: _clouds,
            ),
          );
        },
      ),
    ),
  );
}

class DolphinOceanPainter extends CustomPainter {
  const DolphinOceanPainter(this.image, this.progress, {this.clouds});
  final OriginalCloudLayers? clouds;
  final ui.Image image;
  final double progress;
  static Offset pointAt(Offset p, double progress) {
    final phase = progress * 2 * math.pi;
    final edge = math.sin(p.dx * math.pi);
    var dx = 0.0; // Preserve original pink-cloud silhouettes.
    final water = ((p.dy - .63) / .15).clamp(0.0, 1.0);
    dx +=
        .022 *
        (math.sin(phase * 6 + p.dy * 25) - math.sin(p.dy * 25)) *
        water *
        edge;
    final dy =
        .008 *
        (math.cos(phase * 6 + p.dx * 12) - math.cos(p.dx * 12)) *
        water *
        math.sin(p.dy * math.pi);
    return p + Offset(dx, dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final native = Size(image.width.toDouble(), image.height.toDouble());
    final fit = applyBoxFit(BoxFit.cover, native, size);
    final source = Alignment.center.inscribe(fit.source, Offset.zero & native);
    final dest = Alignment.center.inscribe(fit.destination, Offset.zero & size);
    const cols = 32, rows = 64;
    final positions = Float32List((cols + 1) * (rows + 1) * 2);
    final texture = Float32List(positions.length);
    final indices = <int>[];
    for (var y = 0; y <= rows; y++) {
      for (var x = 0; x <= cols; x++) {
        final p = Offset(x / cols, y / rows),
            moved = pointAt(Offset(x / cols, y / rows), progress);
        final i = (y * (cols + 1) + x) * 2;
        positions[i] = moved.dx * native.width;
        positions[i + 1] = moved.dy * native.height;
        texture[i] = p.dx * native.width;
        texture[i + 1] = p.dy * native.height;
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
    canvas.clipRect(Offset.zero & size);
    canvas.translate(dest.left, dest.top);
    canvas.scale(dest.width / source.width, dest.height / source.height);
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
    mesh.dispose();
    clouds?.paint(canvas, progress);
    final phase = progress * 2 * math.pi;
    const stars = [
      Offset(.30, .037),
      Offset(.415, .04),
      Offset(.86, .041),
      Offset(.14, .087),
      Offset(.40, .15),
      Offset(.115, .211),
      Offset(.486, .20),
    ];
    for (var i = 0; i < stars.length; i++) {
      final alpha = .1 + .22 * (.5 + .5 * math.sin(phase * 8 + i));
      final center = Offset(
        stars[i].dx * native.width,
        stars[i].dy * native.height,
      );
      canvas.drawCircle(
        center,
        7,
        Paint()
          ..color = Colors.white.withValues(alpha: alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(
        center,
        2,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
    // Reflected moonlight stays localized on the water, never a screen overlay.
    for (var i = 0; i < 9; i++) {
      final y = native.height * (.66 + i * .035);
      final x =
          native.width * (.77 - i * .018 + .035 * math.sin(phase * 4 + i * .7));
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width:
              native.width *
              (.06 + i * .014) *
              (.8 + .2 * math.cos(phase * 6 + i * .4)),
          height: 4 + i % 3 * 1.5,
        ),
        Paint()
          ..color = const Color(
            0xFFFFF7E9,
          ).withValues(alpha: .13 + .14 * (.5 + .5 * math.sin(phase * 8 + i)))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
    for (var i = 0; i < 9; i++) {
      final t = (progress * 3 + i / 9) % 1;
      final fade = math.sin(t * math.pi);
      final center = Offset(
        native.width *
            (.08 + (i * .137) % .86 + .012 * math.sin(phase * 4 + i)),
        native.height * (1.08 - t * 1.16),
      );
      final radius = 7.0 + i % 3 * 4;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = const Color(0xFFDAEFFF).withValues(alpha: .04 * fade),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFFEAF5FF).withValues(alpha: .38 * fade),
      );
      canvas.drawCircle(
        center + Offset(-radius * .3, -radius * .4),
        radius * .16,
        Paint()..color = Colors.white.withValues(alpha: .5 * fade),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DolphinOceanPainter old) =>
      old.image != image || old.progress != progress;
}
