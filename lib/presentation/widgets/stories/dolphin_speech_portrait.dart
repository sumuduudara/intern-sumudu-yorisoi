import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:just_audio/just_audio.dart';

import '../../../development/dolphin_mouth_motion.dart';
import '../../../development/dolphin_visemes.dart';
import '../../../development/speech_envelope.dart';
import 'dolphin_radio_layers.dart';

/// Pet Radio only: the approved two-eye watercolor base never switches.
/// Home/Story List continue using their original Dolphin assets.
class DolphinSpeechPortrait extends StatefulWidget {
  const DolphinSpeechPortrait({
    super.key,
    required this.envelope,
    required this.positions,
    required this.states,
    this.layersLoader,
    this.visemes,
    this.composeBody,
    this.height = 240,
  });
  final SpeechEnvelope? envelope;
  final DolphinVisemes? visemes;
  final Stream<Duration> positions;
  final Stream<PlayerState> states;
  final Future<DolphinRadioLayers> Function()? layersLoader;
  // Room-only composition; the approved facial painter and timing stay intact.
  final Widget Function(Widget originalPortrait)? composeBody;
  final double height;

  @override
  State<DolphinSpeechPortrait> createState() => _DolphinSpeechPortraitState();
}

class _DolphinSpeechPortraitState extends State<DolphinSpeechPortrait>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _mouth = DolphinMouthMotion();
  final _audioClock = Stopwatch();
  late final Ticker _ticker;
  StreamSubscription<Duration>? _positions;
  StreamSubscription<PlayerState>? _states;
  DolphinRadioLayers? _layers;
  Duration _position = Duration.zero;
  Duration _previousTick = Duration.zero;
  Duration _time = Duration.zero;
  bool _audible = false;
  bool _motion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick);
    _listen();
    _load();
  }

  void _listen() {
    _positions = widget.positions.listen((value) {
      final expected =
          _position + (_audible ? _audioClock.elapsed : Duration.zero);
      if ((value - expected).abs() > const Duration(milliseconds: 250)) {
        _mouth.reset(); // A seek/replay must not retain the previous syllable.
      }
      _position = value;
      _audioClock.reset();
    });
    _states = widget.states.listen((value) {
      final active =
          value.playing && value.processingState == ProcessingState.ready;
      if (_audible && !active) _position += _audioClock.elapsed;
      _audible = active;
      _audioClock.reset();
      if (active) {
        _audioClock.start();
      } else {
        _audioClock.stop();
        _mouth.reset();
      }
      if (mounted) setState(() {});
    });
  }

  Future<void> _load() async {
    try {
      final layers = await (widget.layersLoader ?? DolphinRadioLayers.load)();
      if (!mounted) {
        layers.dispose();
        return;
      }
      setState(() => _layers = layers);
      _updateMotion();
    } catch (_) {
      // A missing artwork layer keeps the approved static base and audio usable.
    }
  }

  void _tick(Duration elapsed) {
    final delta = elapsed - _previousTick;
    _previousTick = elapsed;
    _time += delta;
    final envelope = widget.envelope;
    final position =
        _position + (_audible ? _audioClock.elapsed : Duration.zero);
    var level = 0.0;
    if (envelope != null &&
        position.inMilliseconds >= 0 &&
        position.inMilliseconds < envelope.durationMs) {
      level = envelope.levels[position.inMilliseconds ~/ envelope.frameMs];
    }
    _mouth.update(
      level,
      delta,
      audible: _audible && _motion && envelope != null,
    );
    setState(() {});
  }

  void _updateMotion() {
    _motion =
        _layers != null &&
        (WidgetsBinding.instance.lifecycleState == null ||
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (_motion && !_ticker.isActive) {
      _previousTick = Duration.zero;
      _ticker.start();
    } else if (!_motion) {
      _ticker.stop();
      _mouth.reset();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotion();
  }

  @override
  void didUpdateWidget(DolphinSpeechPortrait oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positions != widget.positions ||
        oldWidget.states != widget.states) {
      _positions?.cancel();
      _states?.cancel();
      _audioClock.stop();
      _audioClock.reset();
      _position = Duration.zero;
      _audible = false;
      _mouth.reset();
      _listen();
    }
    if (oldWidget.envelope != widget.envelope) {
      _mouth.reset();
      _updateMotion();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _updateMotion();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positions?.cancel();
    _states?.cancel();
    _ticker.dispose();
    _audioClock.stop();
    _layers?.dispose();
    super.dispose();
  }

  double get _blink {
    if (!_motion) return 0;
    final phase = (_time.inMicroseconds / 1000000) % 5.2;
    if (phase >= 4.88 && phase < 5) {
      return (1 - math.cos((phase - 4.88) / .12 * math.pi)) / 2;
    }
    if (phase >= 5 && phase < 5.05) return 1;
    if (phase >= 5.05 && phase < 5.2) {
      return (1 + math.cos((phase - 5.05) / .15 * math.pi)) / 2;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final position =
        _position + (_audible ? _audioClock.elapsed : Duration.zero);
    final openness = !_audible || !_motion
        ? 0.0
        : widget.visemes?.opennessAt(position) ?? _mouth.openness;
    final mouthState = openness == 0
        ? MouthState.closed
        : openness <= .42
        ? MouthState.halfOpen
        : MouthState.open;
    final seconds = _time.inMicroseconds / 1000000;
    return SizedBox(
      height: widget.height,
      child: AspectRatio(
        aspectRatio: 381 / 660,
        child: Transform.translate(
          key: const ValueKey('dolphin-floating'),
          offset: Offset(
            0,
            _motion ? 1.3 * math.sin(seconds * 2 * math.pi / 8) : 0,
          ),
          child: Transform.scale(
            alignment: Alignment.bottomCenter,
            scaleY: _motion
                ? 1 + .006 * math.sin(seconds * 2 * math.pi / 6)
                : 1,
            child: _compose(
              _layers == null
                  ? Image.asset(
                      dolphinRadioBaseAsset,
                      fit: BoxFit.fill,
                      semanticLabel: 'イルカのラジオ',
                    )
                  : Semantics(
                      label: 'イルカのラジオ',
                      image: true,
                      child: CustomPaint(
                        key: ValueKey('dolphin-mouth-${mouthState.name}'),
                        painter: DolphinRadioPainter(
                          _layers!,
                          openness,
                          _blink,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compose(Widget portrait) =>
      widget.composeBody?.call(portrait) ?? portrait;
}

/// Rendering matches the approved Canvas preview; only raster layers change.
class DolphinRadioPainter extends CustomPainter {
  const DolphinRadioPainter(this.layers, this.openness, this.blink);
  final DolphinRadioLayers layers;
  final double openness;
  final double blink;
  static const referenceSize = Size(381, 660);
  static final eyeRects = [
    Rect.fromLTWH(
      424 / 953 * 381,
      321 / 1651 * 660,
      120 / 953 * 381,
      122 / 1651 * 660,
    ),
    Rect.fromLTWH(
      797 / 953 * 381,
      291 / 1651 * 660,
      64 / 953 * 381,
      86 / 1651 * 660,
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 381, size.height / 660);
    canvas.saveLayer(Offset.zero & referenceSize, Paint());
    final paint = Paint()..filterQuality = FilterQuality.medium;
    canvas.drawImage(layers['base'], Offset.zero, paint);
    paint.blendMode = BlendMode.srcATop;
    if (openness > .001) {
      if (openness < .999) {
        paint.color = Colors.white.withValues(
          alpha: (openness / .42).clamp(0.0, 1.0),
        );
        canvas.drawImage(layers['half'], Offset.zero, paint);
      }
      if (openness > .42) {
        paint.color = Colors.white.withValues(
          alpha: ((openness - .42) / .58).clamp(0.0, 1.0),
        );
        canvas.drawImage(layers['open'], Offset.zero, paint);
      }
    }
    if (blink > 0) {
      paint.color = Colors.white;
      for (var i = 0; i < eyeRects.length; i++) {
        final eye = eyeRects[i];
        final rect = Rect.fromLTWH(
          eye.left,
          eye.top,
          eye.width,
          eye.height * blink.clamp(0.0, 1.0),
        );
        if (rect.height > 0) {
          canvas.drawImageRect(
            layers[i == 0 ? 'leftEye' : 'rightEye'],
            rect,
            rect,
            paint,
          );
        }
      }
      paint.color = Colors.white.withValues(
        alpha: ((blink - .6) / .4).clamp(0.0, 1.0),
      );
      canvas.drawImage(layers['lashes'], Offset.zero, paint);
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(DolphinRadioPainter old) =>
      layers != old.layers || openness != old.openness || blink != old.blink;
}
