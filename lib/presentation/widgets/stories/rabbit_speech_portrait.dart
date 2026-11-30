import 'dart:async';
import 'dart:math' as math;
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

class _RabbitSpeechPortraitState extends State<RabbitSpeechPortrait> {
  Map<RabbitFace, ui.Image> _images = const {};

  @override
  void initState() {
    super.initState();
    _loadFaces();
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
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PetSpeechPortrait(
    pet: StoryPet.rabbit,
    envelope: widget.envelope,
    positions: widget.positions,
    states: widget.states,
    facePainter: (mouth, blink) => RabbitFacePainter(_images, mouth, blink),
  );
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
