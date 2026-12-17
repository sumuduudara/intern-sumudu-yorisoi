import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../development/speech_envelope.dart';
import '../../../domain/stories/story_draft.dart';

String petPortraitAsset(StoryPet pet) =>
    'assets/images/story_list/pet_${pet.name}.png';

Size petPortraitSize(StoryPet pet) => switch (pet) {
  StoryPet.rabbit => const Size(92, 160),
  StoryPet.dog => const Size(130, 150),
  StoryPet.dolphin => const Size(90, 156),
  StoryPet.cat => const Size(573, 752),
};

/// Debug prototype: the original PNG is never changed. Small runtime patches
/// use fur pixels from the same image; eyes/mouth are the only repainted areas.
// Cat deliberately keeps its separately verified portrait implementation.
class PetSpeechPortrait extends StatefulWidget {
  const PetSpeechPortrait({
    super.key,
    required this.pet,
    required this.envelope,
    required this.positions,
    required this.states,
    this.facePainter,
    this.bodyPainter,
    this.animatedFacePainter,
    this.portraitClip = Clip.hardEdge,
  });
  final StoryPet pet;
  final SpeechEnvelope? envelope;
  final Stream<Duration> positions;
  final Stream<PlayerState> states;
  final CustomPainter Function(MouthState mouth, double blink)? facePainter;
  final CustomPainter Function(ui.Image image, double time)? bodyPainter;
  final Clip portraitClip;
  final CustomPainter Function(MouthState mouth, double blink, double time)?
  animatedFacePainter;

  @override
  State<PetSpeechPortrait> createState() => _PetSpeechPortraitState();
}

/// Coordinates follow each original PNG's native pixels, not a shared face.
/// Closed mouths render the untouched artwork. No image file is rewritten.
class PetFacePainter extends CustomPainter {
  const PetFacePainter(this.pet, this.source, this.mouth, this.blink);
  final StoryPet pet;
  final ui.Image? source;
  final MouthState mouth;
  final double blink;

  @override
  void paint(Canvas canvas, Size size) {
    final image = source;
    if (image == null) return;
    final native = petPortraitSize(pet);
    canvas.save();
    canvas.scale(size.width / native.width, size.height / native.height);
    final ink = Paint()
      ..color = const Color(0xFF815B49)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .55
      ..strokeCap = StrokeCap.round;
    if (mouth != MouthState.closed) {
      if (pet == StoryPet.dolphin) {
        // Side-facing beak: open beneath the original curved smile.
        final depth = mouth == MouthState.open ? 7.0 : 3.0;
        final opening = Path()
          ..moveTo(55, 44.5)
          ..cubicTo(64, 49, 76, 41.5, 85, 42)
          ..cubicTo(79, 44 + depth, 65, 48 + depth, 55, 44.5)
          ..close();
        canvas.drawPath(opening, Paint()..color = const Color(0xFF704239));
        canvas.drawPath(opening, ink);
        canvas.save();
        canvas.clipPath(opening);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(69, 47 + depth * .6),
            width: 12,
            height: 3,
          ),
          Paint()..color = const Color(0xFFDDA19E),
        );
        canvas.restore();
      } else if (pet == StoryPet.rabbit || pet == StoryPet.dog) {
        final rabbit = pet == StoryPet.rabbit;
        // Keep the original smile corners and fur; only open its center.
        final center = rabbit
            ? const Offset(46.5, 85.5)
            : const Offset(62.5, 66.5);
        final open = mouth == MouthState.open;
        final width = rabbit ? (open ? 5.5 : 4.5) : (open ? 9.0 : 7.0);
        final height = rabbit ? (open ? 4.5 : 2.1) : (open ? 6.5 : 3.0);
        final opening = Rect.fromCenter(
          center: center,
          width: width,
          height: height,
        );
        canvas.drawOval(opening, Paint()..color = const Color(0xFF704239));
        canvas.drawOval(opening, ink);
        canvas.save();
        canvas.clipPath(Path()..addOval(opening));
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(center.dx, opening.bottom - .6),
            width: width * .6,
            height: height * .35,
          ),
          Paint()..color = const Color(0xFFDDA19E),
        );
        canvas.restore();
      }
    }
    if (blink > .05) {
      final eyes = switch (pet) {
        StoryPet.rabbit => [
          const Rect.fromLTWH(22, 70, 13, 12),
          const Rect.fromLTWH(56, 66, 12, 13),
        ],
        StoryPet.dog => [
          const Rect.fromLTWH(37, 43, 13, 13),
          const Rect.fromLTWH(76, 43, 14, 14),
        ],
        StoryPet.dolphin => [const Rect.fromLTWH(41, 33, 11, 11)],
        StoryPet.cat => <Rect>[],
      };
      for (final eye in eyes) {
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
          Rect.fromLTWH(
            eye.left,
            pet == StoryPet.dog ? 28 : eye.top - 9,
            eye.width,
            5,
          ),
          lid,
          Paint(),
        );
        final lashY = eye.top + eye.height * (1 - .5 * blink);
        canvas.drawPath(
          Path()
            ..moveTo(eye.left + 1, lashY)
            ..quadraticBezierTo(eye.center.dx, lashY + 2, eye.right - 1, lashY),
          ink,
        );
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PetFacePainter old) =>
      pet != old.pet ||
      source != old.source ||
      mouth != old.mouth ||
      blink != old.blink;
}

class _PetSpeechPortraitState extends State<PetSpeechPortrait>
    with SingleTickerProviderStateMixin {
  late final AnimationController _idle;
  final Stopwatch _clock = Stopwatch();
  Duration _position = Duration.zero;
  bool _audible = false;
  bool _reduceMotion = false;
  ui.Image? _source;
  StreamSubscription<Duration>? _positions;
  StreamSubscription<PlayerState>? _states;

  @override
  void initState() {
    super.initState();
    _idle = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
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
  }

  Future<void> _loadImage() async {
    final bytes = await rootBundle.load(petPortraitAsset(widget.pet));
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
    if (_reduceMotion ||
        (widget.envelope == null && widget.bodyPainter == null) ||
        !TickerMode.valuesOf(context).enabled) {
      _idle.stop();
    } else if (!_idle.isAnimating) {
      _idle.repeat();
    }
  }

  @override
  void didUpdateWidget(PetSpeechPortrait oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.envelope != widget.envelope ||
        (oldWidget.bodyPainter == null) != (widget.bodyPainter == null)) {
      if (!_reduceMotion &&
          (widget.envelope != null || widget.bodyPainter != null) &&
          TickerMode.valuesOf(context).enabled) {
        _idle.repeat();
      } else {
        _idle.stop();
      }
    }
  }

  @override
  void dispose() {
    _positions?.cancel();
    _states?.cancel();
    _idle.dispose();
    _source?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 240,
    child: AspectRatio(
      aspectRatio: petPortraitSize(widget.pet).aspectRatio,
      child: AnimatedBuilder(
        animation: _idle,
        builder: (context, _) {
          final time = _idle.value * 6;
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
          return Transform.translate(
            offset: Offset.zero,
            child: Transform.scale(
              alignment: Alignment.bottomCenter,
              scaleY: _reduceMotion
                  ? 1
                  : 1 + .006 * math.sin(time * math.pi / 3),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: widget.portraitClip,
                children: [
                  if (widget.bodyPainter != null && _source != null)
                    CustomPaint(
                      painter: widget.bodyPainter!(
                        _source!,
                        _reduceMotion ? 0 : time,
                      ),
                    )
                  else
                    Image.asset(
                      petPortraitAsset(widget.pet),
                      fit: BoxFit.fill,
                      semanticLabel: '${widget.pet.name} radio',
                    ),
                  IgnorePointer(
                    child: CustomPaint(
                      key: ValueKey('${widget.pet.name}-mouth-${mouth.name}'),
                      painter:
                          widget.animatedFacePainter?.call(
                            mouth,
                            blink,
                            _reduceMotion ? 0 : time,
                          ) ??
                          widget.facePainter?.call(mouth, blink) ??
                          PetFacePainter(widget.pet, _source, mouth, blink),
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
