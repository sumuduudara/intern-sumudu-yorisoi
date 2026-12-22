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

/// Only small registered facial regions are painted over the original Dog.
/// The full-body source sprites are never switched as the base portrait.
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

class _DogSpeechPortraitState extends State<DogSpeechPortrait> {
  Map<DogFace, ui.Image> _images = const {};

  @override
  void initState() {
    super.initState();
    _loadFaces();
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
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PetSpeechPortrait(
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
