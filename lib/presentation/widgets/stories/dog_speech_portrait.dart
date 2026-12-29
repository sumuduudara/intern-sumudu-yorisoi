import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../development/speech_envelope.dart';
import '../../../domain/stories/story_draft.dart';
import 'pet_speech_portrait.dart';
import 'dog_seated_motion.dart';

enum DogFace { closed, halfOpen, open, blink }

String dogFaceAsset(DogFace state) => switch (state) {
  DogFace.closed => 'assets/images/pets/dog_mouth_closed.png',
  DogFace.halfOpen => 'assets/images/pets/dog_mouth_half_open.png',
  DogFace.open => 'assets/images/pets/dog_mouth_open.png',
  DogFace.blink => 'assets/images/pets/dog_blink.png',
};

/// The original seated portrait remains available during loading and reduced motion.
class DogSpeechPortrait extends StatefulWidget {
  const DogSpeechPortrait({
    super.key,
    required this.envelope,
    required this.positions,
    required this.states,
  });
  final SpeechEnvelope? envelope;
  final Stream<Duration> positions;
  final Stream<PlayerState> states;

  @override
  State<DogSpeechPortrait> createState() => _DogSpeechPortraitState();
}

class _DogSpeechPortraitState extends State<DogSpeechPortrait>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final _clock = Stopwatch();
  Duration _position = Duration.zero;
  late final StreamSubscription<Duration> _positions;
  late final StreamSubscription<PlayerState> _states;
  ui.Image? _body;
  ui.Image? _mouths;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _syncTicker();
  }

  void _syncTicker() {
    if (_clock.isRunning && !_reduced && TickerMode.valuesOf(context).enabled) {
      if (!_ticker.isAnimating) _ticker.repeat();
    } else {
      _ticker.stop();
    }
  }

  Future<ui.Image> _decode(String name) async {
    final data = await rootBundle.load(
      'assets/images/story_list/dog_animation/$name',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> _loadLoop() async {
    ui.Image? body;
    try {
      body = await _decode('seated_loop.webp');
      final mouths = await _decode('seated_mouths.png');
      if (!mounted) {
        mouths.dispose();
        body.dispose();
        return;
      }
      setState(() {
        _body = body;
        _mouths = mouths;
      });
    } on Exception {
      body?.dispose();
      // Keep the original seated Dog when a texture cannot be decoded.
    }
  }

  Map<DogFace, ui.Image> _images = const {};

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _positions = widget.positions.listen((position) {
      _position = position;
      _clock.reset();
      if (!_clock.isRunning && mounted) setState(() {});
    });
    _states = widget.states.listen((state) {
      if (!mounted) return;
      final active =
          state.playing && state.processingState == ProcessingState.ready;
      if (active == _clock.isRunning) return;
      if (active) {
        _clock.start();
      } else {
        _position += _clock.elapsed;
        _clock
          ..stop()
          ..reset();
      }
      _syncTicker();
      setState(() {});
    });
    _loadFaces();
    unawaited(_loadLoop());
  }

  Future<void> _loadFaces() async {
    final loaded = <DogFace, ui.Image>{};
    try {
      for (final state in DogFace.values) {
        final data = await rootBundle.load(dogFaceAsset(state));
        // Half resolution still exceeds the tiny facial display size, while
        // keeping four decoded textures light on the development Mac.
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
          targetWidth: 543,
        );
        loaded[state] = (await codec.getNextFrame()).image;
        codec.dispose();
      }
      if (!mounted) {
        for (final image in loaded.values) {
          image.dispose();
        }
        return;
      }
      // All states become ready together: no empty frames during playback.
      setState(() => _images = Map.unmodifiable(loaded));
    } catch (_) {
      for (final image in loaded.values) {
        image.dispose();
      }
      // Original artwork and audio remain usable if a debug asset is missing.
    }
  }

  @override
  void dispose() {
    _positions.cancel();
    _states.cancel();
    _ticker.dispose();
    _body?.dispose();
    _mouths?.dispose();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = _body;
    final mouths = _mouths;
    final envelope = widget.envelope;
    if (!_reduced && body != null && mouths != null && envelope != null) {
      return SizedBox(
        height: 240,
        child: AspectRatio(
          aspectRatio: petPortraitSize(StoryPet.dog).aspectRatio,
          child: AnimatedBuilder(
            animation: _ticker,
            builder: (context, _) {
              final position = _position + _clock.elapsed;
              final mouth = envelope.at(position, audible: _clock.isRunning);
              return Semantics(
                label: 'いぬのラジオ',
                image: true,
                child: CustomPaint(
                  key: ValueKey('dog-mouth-${mouth.name}'),
                  painter: DogLoopPainter(body, mouths, position, mouth),
                ),
              );
            },
          ),
        ),
      );
    }
    return PetSpeechPortrait(
      pet: StoryPet.dog,
      envelope: widget.envelope,
      positions: widget.positions,
      states: widget.states,
      bodyPainter: (image, time) => DogSeatedPainter(image, time),
      portraitClip: Clip.none,
      animatedFacePainter: (mouth, blink, time) =>
          DogFacePainter(_images, mouth, blink, time: time),
    );
  }
}

/// Each frame carries three registered mouth patches below the nose.
class DogLoopPainter extends CustomPainter {
  DogLoopPainter(this.body, this.mouths, Duration position, this.mouth)
    : frame = frameAt(position);

  final ui.Image body;
  final ui.Image mouths;
  final int frame;
  final MouthState mouth;

  static int frameAt(Duration position) {
    // Reverse at each end without holding the endpoint for a second frame.
    final step =
        position.inMicroseconds * 15 ~/ Duration.microsecondsPerSecond % 298;
    return step < 150 ? step : 298 - step;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final column = frame % 10;
    final row = frame ~/ 10;
    final scale = size.height / 236;
    final paint = Paint()..filterQuality = FilterQuality.low;
    canvas.save();
    canvas.translate(size.width / 2 - 115 * scale, size.height - 245 * scale);
    canvas.scale(scale);
    canvas.drawImageRect(
      body,
      Rect.fromLTWH(column * 238.0, row * 252.0, 238, 252),
      const Rect.fromLTWH(0, 0, 238, 252),
      paint,
    );
    canvas.drawImageRect(
      mouths,
      Rect.fromLTWH((column * 3 + mouth.index) * 84.0, row * 42.0, 84, 42),
      const Rect.fromLTWH(70, 98, 84, 42),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(DogLoopPainter old) =>
      frame != old.frame ||
      mouth != old.mouth ||
      body != old.body ||
      mouths != old.mouths;
}

class DogFacePainter extends CustomPainter {
  const DogFacePainter(this.images, this.mouth, this.blink, {this.time = 0});
  final Map<DogFace, ui.Image> images;
  final MouthState mouth;
  final double blink;
  final double time;

  // Fixed masks in the original 130 x 150 PNG's coordinates. Mouth/eyes are
  // independent, so blinking never swaps the mouth or moves the body.
  static const mouthBounds = Rect.fromLTWH(50, 61.5, 26, 18);
  static const eyeBounds = [
    Rect.fromLTWH(35.5, 41, 17, 17),
    Rect.fromLTWH(74, 41.5, 18, 18),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (images.length != DogFace.values.length) return;
    canvas.save();
    canvas.scale(size.width / 130, size.height / 150);
    DogSeatedMotion.transformHead(canvas, time);
    final face = switch (mouth) {
      MouthState.closed => DogFace.closed,
      MouthState.halfOpen => DogFace.halfOpen,
      MouthState.open => DogFace.open,
    };
    _patch(canvas, face, mouthBounds, 1);
    if (blink > .01) {
      for (final eye in eyeBounds) {
        _patch(canvas, DogFace.blink, eye, blink);
      }
    }
    canvas.restore();
  }

  void _patch(Canvas canvas, DogFace state, Rect bounds, double opacity) {
    final image = images[state]!;
    // Nose anchors were inspected in each supplied image; the rotation also
    // matches the original Dog's slightly tilted eye line.
    final nose = switch (state) {
      DogFace.closed => const Offset(520, 550),
      DogFace.halfOpen => const Offset(526, 551),
      DogFace.open => const Offset(527, 546),
      DogFace.blink => const Offset(528, 552),
    };
    canvas.saveLayer(
      bounds.inflate(2),
      Paint()..color = Colors.white.withValues(alpha: opacity.clamp(0.0, 1.0)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds.deflate(.7), const Radius.circular(3)),
      Paint()
        ..color = Colors.white
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6),
    );
    canvas.save();
    canvas.translate(62.5, 57.5);
    canvas.rotate(.4 * math.pi / 180);
    canvas.scale(.126);
    canvas.translate(-nose.dx, -nose.dy);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      const Rect.fromLTWH(0, 0, 1086, 1448),
      Paint()..blendMode = BlendMode.srcIn,
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(DogFacePainter old) =>
      images != old.images ||
      mouth != old.mouth ||
      blink != old.blink ||
      time != old.time;
}
