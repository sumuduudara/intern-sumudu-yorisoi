import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'original_cloud_layers.dart';

const dogRoomBackgroundAsset =
    'assets/images/story_list/dog_room_background.png';

/// Dog-only background layer; the existing character and player stay separate.
/// Original watercolor cloud layers drift rigidly behind the fixed trees.
class DogRoomBackdrop extends StatefulWidget {
  const DogRoomBackdrop({super.key});

  @override
  State<DogRoomBackdrop> createState() => _DogRoomBackdropState();
}

class _DogRoomBackdropState extends State<DogRoomBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _wind;
  ui.Image? _image;
  OriginalCloudLayers? _clouds;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wind = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await rootBundle.load(dogRoomBackgroundAsset);
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      OriginalCloudLayers? clouds;
      try {
        clouds = await OriginalCloudLayers.load('dog', image);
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
      // Keep the static asset fallback if animated decoding is unavailable.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncMotion();

  void _syncMotion() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final visible = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!visible ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _wind.stop();
    } else if (!_wind.isAnimating) {
      _wind.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wind.dispose();
    _clouds?.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: IgnorePointer(
      child: AnimatedBuilder(
        animation: _wind,
        builder: (context, _) {
          final image = _image;
          if (image == null) {
            return Image.asset(dogRoomBackgroundAsset, fit: BoxFit.cover);
          }
          return CustomPaint(
            painter: DogRoomPainter(
              image,
              MediaQuery.disableAnimationsOf(context) ? 0 : _wind.value,
              clouds: _clouds,
            ),
          );
        },
      ),
    ),
  );
}

class DogRoomPainter extends CustomPainter {
  const DogRoomPainter(this.image, this.progress, {this.clouds});
  final OriginalCloudLayers? clouds;
  final ui.Image image;
  final double progress;

  static Offset pointAt(Offset p, double progress) {
    return p; // Rigid cloud layers never warp the sky, trees or perspective.
  }

  @override
  void paint(Canvas canvas, Size size) {
    final native = Size(image.width.toDouble(), image.height.toDouble());
    final fit = applyBoxFit(BoxFit.cover, native, size);
    final source = Alignment.center.inscribe(fit.source, Offset.zero & native);
    final dest = Alignment.center.inscribe(fit.destination, Offset.zero & size);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.save();
    canvas.translate(dest.left, dest.top);
    canvas.scale(dest.width / source.width, dest.height / source.height);
    canvas.translate(-source.left, -source.top);
    canvas.drawImage(
      clouds?.textureAt(image, progress) ?? image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.medium,
    );
    clouds?.paint(canvas, progress);
    canvas.restore();
    DogSunlightPainter(progress).paint(canvas, size);
    // A few small pastel petals; the original trees/flowers remain untouched.
    for (var i = 0; i < 7; i++) {
      final t = (progress * 3 + i / 7) % 1;
      final x = size.width * ((i * .193 + t * .24) % 1);
      final y = size.height * (-.04 + t * 1.08);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * math.pi * 2 + i);
      canvas.drawOval(
        const Rect.fromLTWH(-2.5, -1.5, 5, 3),
        Paint()..color = const Color(0x99EFC4CC),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DogRoomPainter old) =>
      old.image != image || old.progress != progress;
}

/// Localized beams follow the original upper-right watercolor sun rays.
/// Feathered edges/ends and continuous sine waves avoid flashes or a screen tint.
class DogSunlightPainter extends CustomPainter {
  const DogSunlightPainter(this.progress);
  final double progress;

  static double angleAt(double progress, int beam) =>
      .32 + beam * .12 + .035 * math.sin(progress * math.pi * 4);

  static double intensityAt(double progress, int beam) =>
      .075 + .025 * math.sin(progress * math.pi * 10 + beam * .7);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final origin = Offset(size.width * .88, -size.height * .025);
    final length = size.height * .82;
    for (var beam = 0; beam < 3; beam++) {
      final width = size.width * (.09 + beam * .018);
      final alpha = intensityAt(progress, beam);
      canvas.save();
      canvas.translate(origin.dx + beam * size.width * .04, origin.dy);
      canvas.rotate(angleAt(progress, beam));
      final path = Path()
        ..moveTo(-size.width * .018, 0)
        ..lineTo(size.width * .018, 0)
        ..lineTo(width, length)
        ..lineTo(-width, length)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFFFFF4CE).withValues(alpha: 0),
              const Color(0xFFFFF4CE).withValues(alpha: alpha),
              const Color(0xFFFFF4CE).withValues(alpha: alpha * .65),
              const Color(0xFFFFF4CE).withValues(alpha: 0),
            ],
            stops: const [0, .12, .6, 1],
          ).createShader(Rect.fromLTRB(-width, 0, width, length)),
      );
      // Dust stays inside its moving beam and fades before each wrap.
      for (var i = 0; i < 6; i++) {
        final t = (progress * 4 + i / 6 + beam * .13) % 1;
        final fade = math.sin(t * math.pi);
        final y = length * (.08 + t * .8);
        final x =
            width * (.15 + t * .6) * math.sin(i * 2.4 + progress * math.pi * 4);
        final center = Offset(x, y);
        canvas.drawCircle(
          center,
          2.2,
          Paint()
            ..color = const Color(0xFFFFEBC1).withValues(alpha: .16 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
        );
        canvas.drawCircle(
          center,
          .7 + (i % 2) * .2,
          Paint()..color = const Color(0xFFFFFAE9).withValues(alpha: .5 * fade),
        );
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DogSunlightPainter old) => old.progress != progress;
}
