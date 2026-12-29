import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../development/speech_envelope.dart';
import '../../../domain/stories/story_draft.dart';
import 'pet_speech_portrait.dart';

enum RabbitFace { closed, halfOpen, open, blink }

String rabbitFaceAsset(RabbitFace state) => switch (state) {
  RabbitFace.closed => 'assets/images/pets/rabbit_mouth_closed.png',
  RabbitFace.halfOpen => 'assets/images/pets/rabbit_mouth_half_open.png',
  RabbitFace.open => 'assets/images/pets/rabbit_mouth_open.png',
  RabbitFace.blink => 'assets/images/pets/rabbit_blink.png',
};

/// Only small registered facial regions are painted over the original Rabbit.
/// The full-body source sprites are never switched as the base portrait.
class RabbitSpeechPortrait extends StatefulWidget {
  const RabbitSpeechPortrait({
    super.key,
    required this.envelope,
    required this.positions,
    required this.states,
  });
  final SpeechEnvelope? envelope;
  final Stream<Duration> positions;
  final Stream<PlayerState> states;

  @override
  State<RabbitSpeechPortrait> createState() => _RabbitSpeechPortraitState();
}

class _RabbitSpeechPortraitState extends State<RabbitSpeechPortrait>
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
      'assets/images/story_list/rabbit_animation/$name',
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
      // Keep the original seated Rabbit when a texture cannot be decoded.
    }
  }

  Map<RabbitFace, ui.Image> _images = const {};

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
    final loaded = <RabbitFace, ui.Image>{};
    try {
      for (final state in RabbitFace.values) {
        final data = await rootBundle.load(rabbitFaceAsset(state));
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
          aspectRatio: petPortraitSize(StoryPet.rabbit).aspectRatio,
          child: AnimatedBuilder(
            animation: _ticker,
            builder: (context, _) {
              final position = _position + _clock.elapsed;
              final mouth = envelope.at(position, audible: _clock.isRunning);
              return Semantics(
                label: 'うさぎのラジオ',
                image: true,
                child: CustomPaint(
                  key: ValueKey('rabbit-mouth-${mouth.name}'),
                  painter: RabbitLoopPainter(body, mouths, position, mouth),
                ),
              );
            },
          ),
        ),
      );
    }
    return PetSpeechPortrait(
      pet: StoryPet.rabbit,
      envelope: widget.envelope,
      positions: widget.positions,
      states: widget.states,
      facePainter: (mouth, blink) => RabbitFacePainter(_images, mouth, blink),
      bodyPainter: (image, time) => RabbitSeatedPainter(image, time),
    );
  }
}

/// Each frame carries three registered mouth patches below the nose.
class RabbitLoopPainter extends CustomPainter {
  RabbitLoopPainter(this.body, this.mouths, Duration position, this.mouth)
    : frame = frameAt(position);

  final ui.Image body;
  final ui.Image mouths;
  final int frame;
  final MouthState mouth;

  static int frameAt(Duration position) {
    // Reverse at each end without holding the endpoint for a second frame.
    final step =
        position.inMicroseconds * 24 ~/ Duration.microsecondsPerSecond % 238;
    return step < 120 ? step : 238 - step;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final column = frame % 10;
    final row = frame ~/ 10;
    final scale = size.height / 258;
    final paint = Paint()..filterQuality = FilterQuality.low;
    canvas.save();
    canvas.translate(size.width / 2 - 92 * scale, size.height - 264 * scale);
    canvas.scale(scale);
    canvas.drawImageRect(
      body,
      Rect.fromLTWH(column * 192.0, row * 270.0, 192, 270),
      const Rect.fromLTWH(0, 0, 192, 270),
      paint,
    );
    canvas.drawImageRect(
      mouths,
      Rect.fromLTWH((column * 3 + mouth.index) * 60.0, row * 30.0, 60, 30),
      const Rect.fromLTWH(63, 129, 60, 30),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(RabbitLoopPainter old) =>
      frame != old.frame ||
      mouth != old.mouth ||
      body != old.body ||
      mouths != old.mouths;
}

/// References 09–11 suggest independent relaxed ears, rather than moving the
/// whole head. The original seated PNG stays a single connected texture.
/// Smooth weights fade to zero at each ear root and tail base: no row slices,
/// erased pixels, extra silhouettes, pose swaps or moving paws.
class RabbitSeatedPainter extends CustomPainter {
  const RabbitSeatedPainter(this.image, this.time);
  final ui.Image image;
  final double time;

  static double _ease(double t) {
    final v = t.clamp(0.0, 1.0);
    return v * v * (3 - 2 * v);
  }

  static Offset pointAt(Offset point, double seconds) {
    final phase = seconds * math.pi / 3;
    var result = point;
    void hinge(Offset root, double angle, double weight) {
      final p = point - root;
      final rotated = Offset(
        p.dx * math.cos(angle) - p.dy * math.sin(angle),
        p.dx * math.sin(angle) + p.dy * math.cos(angle),
      );
      result += (rotated - p) * weight;
    }

    hinge(
      const Offset(27, 49),
      .065 * math.sin(phase),
      _ease((50 - point.dy) / 12) * _ease((35 - point.dx) / 8),
    );
    hinge(
      const Offset(58, 48),
      .095 * math.sin(phase * 2) + .02 * math.sin(phase),
      _ease((51 - point.dy) / 12) * _ease((point.dx - 46) / 10),
    );
    hinge(
      const Offset(19, 134),
      .07 * math.sin(phase * 2),
      _ease((22 - point.dx) / 10) *
          _ease((point.dy - 120) / 7) *
          _ease((150 - point.dy) / 6),
    );
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const columns = 46;
    const rows = 80;
    final vertices = Float32List((columns + 1) * (rows + 1) * 2);
    final texture = Float32List(vertices.length);
    final indices = <int>[];
    for (var y = 0; y <= rows; y++) {
      for (var x = 0; x <= columns; x++) {
        final i = (y * (columns + 1) + x) * 2;
        final source = Offset(x * 2.0, y * 2.0);
        final destination = pointAt(source, time);
        vertices[i] = destination.dx;
        vertices[i + 1] = destination.dy;
        texture[i] = source.dx;
        texture[i + 1] = source.dy;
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
      vertices,
      textureCoordinates: texture,
      indices: Uint16List.fromList(indices),
    );
    canvas.save();
    canvas.scale(size.width / 92, size.height / 160);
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
  bool shouldRepaint(RabbitSeatedPainter old) =>
      old.image != image || old.time != time;
}

class RabbitFacePainter extends CustomPainter {
  const RabbitFacePainter(this.images, this.mouth, this.blink);
  final Map<RabbitFace, ui.Image> images;
  final MouthState mouth;
  final double blink;

  // Fixed masks in the original 92 x 160 PNG's coordinates. Mouth/eyes are
  // independent, so blinking never swaps the mouth or moves the body.
  static const mouthBounds = Rect.fromLTWH(39, 81.5, 17, 13);
  static const eyeBounds = [
    Rect.fromLTWH(20.5, 68.5, 16.5, 15),
    Rect.fromLTWH(54, 64.5, 16.5, 16),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (images.length != RabbitFace.values.length) return;
    canvas.save();
    canvas.scale(size.width / 92, size.height / 160);
    final face = switch (mouth) {
      MouthState.closed => RabbitFace.closed,
      MouthState.halfOpen => RabbitFace.halfOpen,
      MouthState.open => RabbitFace.open,
    };
    _patch(canvas, face, mouthBounds, 1);
    if (blink > .01) {
      for (final eye in eyeBounds) {
        _patch(canvas, RabbitFace.blink, eye, blink);
      }
    }
    canvas.restore();
  }

  void _patch(Canvas canvas, RabbitFace state, Rect bounds, double opacity) {
    final image = images[state]!;
    // Nose anchors were inspected in each supplied image; the rotation also
    // matches the original Rabbit's slightly tilted eye line.
    final nose = switch (state) {
      RabbitFace.closed => const Offset(529, 651),
      RabbitFace.halfOpen => const Offset(532, 654),
      RabbitFace.open => const Offset(533, 646),
      RabbitFace.blink => const Offset(531, 656),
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
    canvas.translate(46.5, 79.5);
    canvas.rotate(-5.15 * math.pi / 180);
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
  bool shouldRepaint(RabbitFacePainter old) =>
      images != old.images || mouth != old.mouth || blink != old.blink;
}
