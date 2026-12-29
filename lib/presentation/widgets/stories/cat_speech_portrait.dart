import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../development/speech_envelope.dart';
import 'cat_radio_room_view.dart';

const catPortraitAsset = 'assets/images/story_list/pet_cat.png';

/// Debug prototype: the original PNG is never changed. Small runtime patches
/// use fur pixels from the same image; eyes/mouth are the only repainted areas.
class CatSpeechPortrait extends StatefulWidget {
  const CatSpeechPortrait({
    super.key,
    required this.envelope,
    required this.positions,
    required this.states,
    this.animateTail = false,
  });
  final bool animateTail;
  final SpeechEnvelope? envelope;
  final Stream<Duration> positions;
  final Stream<PlayerState> states;

  @override
  State<CatSpeechPortrait> createState() => _CatSpeechPortraitState();
}

class _CatSpeechPortraitState extends State<CatSpeechPortrait>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _idle;
  final Stopwatch _clock = Stopwatch();
  Duration _position = Duration.zero;
  bool _audible = false;
  bool _reduceMotion = false;
  ui.Image? _source;
  ui.Image? _loop;
  ui.Image? _mouths;
  StreamSubscription<Duration>? _positions;
  StreamSubscription<PlayerState>? _states;

  @override
  void initState() {
    super.initState();
    _idle = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    WidgetsBinding.instance.addObserver(this);
    _positions = widget.positions.listen((value) {
      _position = value;
      _clock.reset();
    });
    _states = widget.states.listen((value) {
      final active =
          value.playing && value.processingState == ProcessingState.ready;
      if (!active && _audible) _position += _clock.elapsed;
      _audible = active;
      _clock.reset();
      if (active) {
        _clock.start();
      } else {
        _clock.stop();
      }
      if (mounted) setState(() {});
    });
    _loadImage();
    if (widget.animateTail) {
      unawaited(_loadLoop());
      unawaited(_loadLoop(mouths: true));
    }
  }

  Future<void> _loadLoop({bool mouths = false}) async {
    try {
      final bytes = await rootBundle.load(
        mouths
            ? 'assets/images/story_list/cat_animation/seated_mouths.png'
            : 'assets/images/story_list/cat_animation/seated_loop.webp',
      );
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      try {
        final image = (await codec.getNextFrame()).image;
        if (!mounted) {
          image.dispose();
          return;
        }
        setState(() {
          if (mouths) {
            _mouths = image;
          } else {
            _loop = image;
          }
        });
      } finally {
        codec.dispose();
      }
    } on Exception {
      // Keep the original seated artwork if the animation cannot be decoded.
      return;
    }
  }

  Future<void> _loadImage() async {
    final bytes = await rootBundle.load(catPortraitAsset);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    if (!mounted) {
      image.dispose();
      return;
    }
    setState(() => _source = image);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncIdle();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncIdle();

  void _syncIdle() => syncCatRoomAnimation(context, _idle);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positions?.cancel();
    _states?.cancel();
    _idle.dispose();
    _source?.dispose();
    _loop?.dispose();
    _mouths?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 240,
    child: AspectRatio(
      aspectRatio: 573 / 752,
      child: AnimatedBuilder(
        animation: _idle,
        builder: (context, _) {
          final loop = _loop;
          if (widget.animateTail && !_reduceMotion && loop != null) {
            final position =
                _position + (_audible ? _clock.elapsed : Duration.zero);
            return Semantics(
              label: 'ねこのラジオ',
              image: true,
              child: CustomPaint(
                key: const ValueKey('cat-video-portrait'),
                painter: CatLoopPainter(
                  loop,
                  position,
                  mouths: widget.envelope == null ? null : _mouths,
                  mouth:
                      widget.envelope?.at(position, audible: _audible) ??
                      MouthState.closed,
                ),
              ),
            );
          }
          final idleTime = _idle.value * 18;
          final time = idleTime % 6;

          double gazePulse(double start) {
            final t = (idleTime - start) / 2.5;
            if (_reduceMotion || t < 0 || t > 1) return 0;
            return math.pow(math.sin(t * math.pi), 2).toDouble();
          }

          final gaze = Offset(
            -6 * gazePulse(2) + 6 * gazePulse(7),
            -7 * gazePulse(11) + 7 * gazePulse(14),
          );
          final tilt = _reduceMotion || idleTime < 12
              ? 0.0
              : .025 *
                    math
                        .pow(math.sin((idleTime - 12) * math.pi / 6), 2)
                        .toDouble() *
                    math.sin((idleTime - 12) * math.pi / 3);
          final blink = _reduceMotion
              ? 0.0
              : (1 - ((time - 5.1).abs() / .10)).clamp(0.0, 1.0);
          final mouth = _reduceMotion
              ? MouthState.closed
              : widget.envelope?.at(
                      _position + (_audible ? _clock.elapsed : Duration.zero),
                      audible: _audible,
                    ) ??
                    MouthState.closed;
          return Transform.rotate(
            angle: tilt,
            alignment: Alignment.bottomCenter,
            child: Transform.scale(
              alignment: Alignment.bottomCenter,
              scaleY: _reduceMotion
                  ? 1
                  : 1 + .006 * math.sin(time * math.pi / 3),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.animateTail && !_reduceMotion && _audible) ...[
                    Transform.rotate(
                      angle: .12 * math.sin(time * math.pi / 3),
                      alignment: const Alignment(
                        468 / 573 * 2 - 1,
                        653 / 752 * 2 - 1,
                      ),
                      child: Image.asset(
                        'assets/images/story_list/cat_animation/complete/seated_tail.png',
                        fit: BoxFit.fill,
                      ),
                    ),
                    Image.asset(
                      'assets/images/story_list/cat_animation/complete/seated_body.png',
                      fit: BoxFit.fill,
                      semanticLabel: 'ねこのラジオ',
                    ),
                  ] else
                    Image.asset(
                      catPortraitAsset,
                      fit: BoxFit.fill,
                      semanticLabel: 'ねこのラジオ',
                    ),
                  IgnorePointer(
                    child: CustomPaint(
                      key: ValueKey('cat-mouth-${mouth.name}'),
                      painter: CatFacePainter(
                        _source,
                        mouth,
                        blink,
                        gaze: gaze,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

class CatFacePainter extends CustomPainter {
  const CatFacePainter(
    this.source,
    this.mouth,
    this.blink, {
    this.gaze = Offset.zero,
  });
  final Offset gaze;
  final ui.Image? source;
  final MouthState mouth;
  final double blink;

  @override
  void paint(Canvas canvas, Size size) {
    final image = source;
    if (image == null) return;
    canvas.save();
    canvas.scale(size.width / 573, size.height / 752);
    final ink = Paint()
      ..color = const Color(0xFF815B49)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    if (mouth != MouthState.closed) {
      // Sample unmarked cheek fur immediately below the original mouth.
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(178, 307, 98, 34),
          const Radius.circular(12),
        ),
      );
      canvas.drawImageRect(
        image,
        const Rect.fromLTWH(178, 343, 98, 34),
        const Rect.fromLTWH(178, 307, 98, 34),
        Paint(),
      );
      canvas.restore();
      canvas.drawLine(const Offset(226, 302), const Offset(226, 315), ink);
      final opening = Rect.fromCenter(
        center: const Offset(226, 324),
        width: mouth == MouthState.open ? 34 : 27,
        height: mouth == MouthState.open ? 25 : 12,
      );
      canvas.drawOval(opening, Paint()..color = const Color(0xFF704239));
      canvas.drawOval(opening.deflate(1), ink);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(226, opening.bottom - 4),
          width: 17,
          height: 5,
        ),
        Paint()..color = const Color(0xFFDDA19E),
      );
      final smile = Path()
        ..moveTo(183, 320)
        ..quadraticBezierTo(194, 338, opening.left, 323)
        ..moveTo(opening.right, 323)
        ..quadraticBezierTo(258, 338, 270, 320);
      canvas.drawPath(smile, ink);
    }
    if (gaze.distance > .05 && blink <= .05) {
      for (final eye in [
        const Rect.fromLTWH(101, 229, 66, 57),
        const Rect.fromLTWH(288, 230, 63, 57),
      ]) {
        canvas.save();
        canvas.clipPath(Path()..addOval(eye.deflate(3)));
        canvas.drawImageRect(
          image,
          eye.inflate(5).shift(-gaze),
          eye.inflate(5),
          Paint()..filterQuality = FilterQuality.high,
        );
        canvas.restore();
      }
    }

    if (blink > .05) {
      for (final eye in [
        const Rect.fromLTWH(91, 215, 84, 78),
        const Rect.fromLTWH(279, 214, 82, 80),
      ]) {
        canvas.save();
        canvas.clipPath(Path()..addOval(eye));
        final lid = Rect.fromLTWH(
          eye.left,
          eye.top,
          eye.width,
          eye.height * blink,
        );
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(eye.left, 340, eye.width, 50),
          lid,
          Paint(),
        );
        final lashY = eye.top + eye.height * (1 - .5 * blink);
        canvas.drawPath(
          Path()
            ..moveTo(eye.left + 6, lashY)
            ..quadraticBezierTo(
              eye.center.dx,
              lashY + 10,
              eye.right - 6,
              lashY,
            ),
          ink,
        );
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CatFacePainter old) =>
      source != old.source ||
      mouth != old.mouth ||
      blink != old.blink ||
      gaze != old.gaze;
}

/// Renders one complete transparent frame from the original Cat footage.
class CatLoopPainter extends CustomPainter {
  CatLoopPainter(
    this.atlas,
    Duration position, {
    this.mouths,
    this.mouth = MouthState.closed,
  }) : frame =
           position.inMicroseconds * 15 ~/ Duration.microsecondsPerSecond % 132;

  final ui.Image atlas;
  final ui.Image? mouths;
  final MouthState mouth;
  final int frame;

  @override
  void paint(Canvas canvas, Size size) {
    final source = Rect.fromLTWH(
      (frame % 12) * 256.0,
      (frame ~/ 12) * 288.0,
      256,
      288,
    );
    // Match the original portrait height and keep the paws on its baseline.
    // The extra transparent margin leaves room for the original head and tail motion.
    final scale = size.height / 258;
    final destination = Rect.fromLTWH(
      size.width / 2 - 128 * scale,
      size.height - 273 * scale,
      256 * scale,
      288 * scale,
    );
    canvas.drawImageRect(
      atlas,
      source,
      destination,
      Paint()..filterQuality = FilterQuality.low,
    );
    // Each tracked patch is transparent outside the mouth below the nose.
    final expressions = mouths;
    if (expressions == null) return;
    canvas.drawImageRect(
      expressions,
      Rect.fromLTWH(
        (frame % 12 * 3 + mouth.index) * 80.0,
        (frame ~/ 12) * 32.0,
        80,
        32,
      ),
      Rect.fromLTWH(
        destination.left + 72 * scale,
        destination.top + 116 * scale,
        80 * scale,
        32 * scale,
      ),
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(CatLoopPainter old) =>
      old.frame != frame ||
      old.atlas != atlas ||
      old.mouths != mouths ||
      old.mouth != mouth;
}
