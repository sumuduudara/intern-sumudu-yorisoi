import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../controllers/pet_room_behavior_controller.dart';
import 'cat_room_behavior_plan.dart';
import 'cat_grounded_rig.dart';
import 'cat_room_effects.dart';
import 'cat_room_design.dart';
import 'cat_room_gait.dart';
import '../../../development/speech_envelope.dart';

const catWalkingInitialRest = Duration(seconds: 1);
const _walkingAssets = 'assets/images/story_list/cat_animation/walking/';
const catRoomCompleteAssets =
    'assets/images/story_list/cat_animation/complete/';
const _extraAssets = 'assets/images/story_list/cat_animation/extra/';

String catWalkingAsset(bool right, int frame) =>
    '${_walkingAssets}walk_${right ? 'right' : 'left'}_'
    '${(frame + 1).toString().padLeft(2, '0')}.png';
String catYarnAsset(int frame) =>
    '${_extraAssets}yarn/cat_visible_${(frame + 1).toString().padLeft(2, '0')}.png';
String catLookingAsset(bool up) =>
    '${_extraAssets}looking_around/look_${up ? '03' : '01'}.png';

List<String> get catRoomActivityAssets => [
  catRigSourceAsset,
  for (final name in ['seated_tail', 'seated_body'])
    '$catRoomCompleteAssets$name.png',
  for (final name in ['background', 'bed', 'seat', 'ball', 'foreground'])
    '$catFinalAssetPath$name.png',
];

/// Debug Cat choreography on the existing audio/behavior clock. A single
/// source-art rig handles every normal pose; the original speaking portrait
/// stays mounted only as an asset-error fallback, never a crossfade layer.
class CatRoomWalker extends StatefulWidget {
  const CatRoomWalker({
    super.key,
    required this.portrait,
    this.playerStates,
    this.initialPlayerState,
    this.enabled = false,
    this.envelope,
    this.positions,
  });

  final SpeechEnvelope? envelope;
  final Stream<Duration>? positions;
  final Widget portrait;
  final Stream<PlayerState>? playerStates;
  final PlayerState? initialPlayerState;
  final bool enabled;

  @override
  State<CatRoomWalker> createState() => _CatRoomWalkerState();
}

class _CatRoomWalkerState extends State<CatRoomWalker>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _clock;
  late final PetRoomBehaviorController _behavior;
  StreamSubscription<PlayerState>? _states;
  StreamSubscription<Duration>? _positions;
  final _speechClock = Stopwatch();
  Duration _audioPosition = Duration.zero;
  ui.Image? _rigSource;
  CatRigArt? _rig;
  PetRoomStep? _renderStep;
  Offset _stepFrom = catRoomInitialPosition;
  bool _facingRight = true, _settlingWalk = false;
  double _completedWalkCycles = 0;

  void _recordStep() {
    if (identical(_renderStep, _behavior.step)) return;
    if (_renderStep?.behavior == PetRoomBehavior.walking) {
      _completedWalkCycles +=
          (_renderStep!.target - _stepFrom).distance / catWalkStride;
    }
    _settlingWalk = _renderStep?.behavior == PetRoomBehavior.walking;
    _facingRight = _behavior.step.faceRight ?? _facingRight;
    _renderStep = _behavior.step;
    _stepFrom = _behavior.from;
  }

  bool get _audible =>
      _playback.playing && _playback.processingState == ProcessingState.ready;
  MouthState get _mouth =>
      widget.envelope?.at(
        _audioPosition + (_audible ? _speechClock.elapsed : Duration.zero),
        audible: _audible && !_reducedMotion && _foreground && _tickerEnabled,
      ) ??
      MouthState.closed;
  late PlayerState _playback;
  Duration? _lastTick;
  bool _reducedMotion = true;
  bool _tickerEnabled = false;
  bool _assetsReady = false;
  bool _preparingAssets = false;
  bool _assetFailure = false;

  PetRoomPosture get _posture =>
      _behavior.step.posture ??
      (_behavior.step.faceRight == null
          ? PetRoomPosture.seated
          : PetRoomPosture.standing);
  double _smooth(double t) {
    final p = t.clamp(0.0, 1.0);
    return p * p * (3 - 2 * p);
  }

  double get _seated => switch (_posture) {
    PetRoomPosture.seated => 1,
    PetRoomPosture.standing => 0,
    PetRoomPosture.rising => 1 - _smooth(_behavior.progress),
    PetRoomPosture.lowering => _smooth(_behavior.progress),
  };

  bool get _foreground => switch (SchedulerBinding.instance.lifecycleState) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
    _ => true,
  };

  bool get _allowed =>
      kDebugMode &&
      widget.enabled &&
      _foreground &&
      !_reducedMotion &&
      _tickerEnabled &&
      _assetsReady &&
      _playback.playing &&
      _playback.processingState == ProcessingState.ready;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _playback =
        widget.initialPlayerState ?? PlayerState(false, ProcessingState.idle);
    final plan = CatRoomBehaviorPlan(
      yarnPosition: () => _behavior.objectPosition('yarn'),
    );
    _behavior = PetRoomBehaviorController(
      initialPosition: catRoomInitialPosition,
      nextStep: plan.next,
      initialRest: catWalkingInitialRest,
      walkingRampFraction: catWalkRamp,
      objects: const {'yarn': catRoomYarnCenter},
    );
    _renderStep = _behavior.step;
    _behavior.addListener(_recordStep);
    _clock = createTicker((elapsed) {
      final previous = _lastTick;
      _lastTick = elapsed;
      if (previous == null) return;
      final delta = elapsed - previous;
      // A missed frame must not jump across the room or rush through poses.
      _behavior.advance(
        delta > const Duration(milliseconds: 100)
            ? const Duration(milliseconds: 100)
            : delta,
      );
    });
    _listenToPlayback();
    _listenToPositions();
    if (_audible) _speechClock.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _reconcile();

  void _listenToPlayback() {
    _states = widget.playerStates?.listen((state) {
      final audible =
          state.playing && state.processingState == ProcessingState.ready;
      if (_audible && !audible) {
        _audioPosition += _speechClock.elapsed;
        _speechClock.stop();
        _speechClock.reset();
      }
      _playback = state;
      if (audible) _speechClock.start();
      _reconcile();
    });
  }

  void _listenToPositions() {
    _positions = widget.positions?.listen((position) {
      _audioPosition = position;
      _speechClock.reset();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reconcile();
  }

  @override
  void didUpdateWidget(CatRoomWalker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playerStates != oldWidget.playerStates) {
      _states?.cancel();
      _listenToPlayback();
    }
    if (widget.initialPlayerState != oldWidget.initialPlayerState &&
        widget.initialPlayerState != null) {
      _playback = widget.initialPlayerState!;
    }
    if (widget.positions != oldWidget.positions) {
      _positions?.cancel();
      _listenToPositions();
    }
    _reconcile();
  }

  void _reconcile() {
    // Preload even while ready/paused, avoiding first-Play decoding flicker.
    if (kDebugMode &&
        widget.enabled &&
        _foreground &&
        _tickerEnabled &&
        !_preparingAssets &&
        _playback.processingState == ProcessingState.ready) {
      unawaited(_prepareAssets());
    }
    _behavior.setActive(_allowed);
    if (_allowed && !_clock.isActive) {
      _lastTick = null;
      _clock.start();
    } else if (!_allowed && _clock.isActive) {
      _clock.stop();
      _lastTick = null;
    }
  }

  Future<void> _prepareAssets() async {
    _preparingAssets = true;
    var failed = false;
    await Future.wait([
      for (final asset in catRoomActivityAssets)
        precacheImage(
          AssetImage(asset),
          context,
          onError: (_, _) => failed = true,
        ),
    ]);
    if (!mounted) return;
    try {
      if (!failed) {
        final bytes = await rootBundle.load(catRigSourceAsset);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final source = (await codec.getNextFrame()).image;
        codec.dispose();
        CatRigArt art;
        try {
          art = await CatRigArt.prepare(source);
        } catch (_) {
          source.dispose();
          rethrow;
        }
        if (!mounted) {
          art.dispose();
          source.dispose();
          return;
        }
        _rigSource = source;
        _rig = art;
      }
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _assetsReady = !failed;
      _assetFailure = failed;
    });
    // A missing asset leaves original narration/playback usable, never a
    // partially decoded character or a substituted ball/cushion.
    _reconcile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _states?.cancel();
    _positions?.cancel();
    _speechClock.stop();
    _rig?.dispose();
    _rigSource?.dispose();
    _behavior.removeListener(_recordStep);
    _clock.dispose();
    _behavior.dispose();
    super.dispose();
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    // Inspector-only: no story, account, URL or audio/user data.
    properties
      ..add(DiagnosticsProperty<bool>('roomActive', _behavior.active))
      ..add(EnumProperty<PetRoomBehavior>('roomBehavior', _behavior.behavior))
      ..add(EnumProperty<PetRoomPosture>('roomPosture', _posture))
      ..add(DoubleProperty('roomSeated', _seated))
      ..add(
        DoubleProperty(
          'roomGaitCycles',
          _completedWalkCycles +
              (_behavior.behavior == PetRoomBehavior.walking
                  ? (_behavior.groundPosition - _behavior.from).distance /
                        catWalkStride
                  : 0),
        ),
      )
      ..add(
        DiagnosticsProperty<Duration>(
          'roomStepDuration',
          _behavior.step.duration,
        ),
      )
      ..add(DiagnosticsProperty<Duration>('roomElapsed', _behavior.elapsed))
      ..add(DiagnosticsProperty<bool>('roomFacingRight', _facingRight))
      ..add(DoubleProperty('roomX', _behavior.position.dx))
      ..add(DoubleProperty('roomFloorY', _behavior.groundPosition.dy))
      ..add(DoubleProperty('roomY', _behavior.position.dy))
      ..add(DoubleProperty('roomYarnX', _behavior.objectPosition('yarn').dx))
      ..add(EnumProperty<MouthState>('roomMouth', _mouth))
      ..add(DiagnosticsProperty<bool>('roomAssetsReady', _assetsReady))
      ..add(DiagnosticsProperty<bool>('roomReducedMotion', _reducedMotion))
      ..add(DiagnosticsProperty<bool>('roomClockActive', _clock.isActive))
      ..add(
        EnumProperty<AppLifecycleState>(
          'roomLifecycle',
          SchedulerBinding.instance.lifecycleState,
        ),
      );
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _behavior,
        builder: (context, _) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final x = width * _behavior.position.dx;
          final floor = height * _behavior.position.dy;
          final unit = height * catRoomPortraitHeight / catRigHeight;
          final behavior = _behavior.behavior;
          final preparing =
              _posture == PetRoomPosture.standing &&
              _behavior.step.duration == catGaitReadyDuration;
          final right = _facingRight;
          final distance = (_behavior.groundPosition - _behavior.from).distance;
          final cycles =
              _completedWalkCycles +
              (behavior == PetRoomBehavior.walking
                  ? distance / catWalkStride
                  : 0);
          final gaitBlend = behavior == PetRoomBehavior.walking
              ? 1.0
              : preparing
              ? _smooth(_behavior.progress)
              : _settlingWalk
              ? 1 - _smooth(_behavior.progress)
              : 0.0;
          final ball = _behavior.objectPosition('yarn');
          final time = _behavior.time.inMicroseconds / 1000000;
          final bed = Positioned.fromRect(
            key: const Key('cat-room-bed-layer'),
            rect: Rect.fromLTWH(
              width * catBedBounds.left,
              height * catBedBounds.top,
              width * catBedBounds.width,
              height * catBedBounds.height,
            ),
            child: Image.asset(
              '${catFinalAssetPath}bed.png',
              key: const Key('cat-room-bed'),
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
            ),
          );
          final chair = Positioned.fromRect(
            key: const Key('cat-room-chair-layer'),
            rect: Rect.fromLTWH(
              width * catSeatBounds.left,
              height * catSeatBounds.top,
              width * catSeatBounds.width,
              height * catSeatBounds.height,
            ),
            child: Image.asset(
              '${catFinalAssetPath}seat.png',
              key: const Key('cat-room-chair'),
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
            ),
          );
          final ballWidget = Positioned(
            key: const Key('cat-room-ball-layer'),
            left: width * ball.dx - width * .05,
            top: height * ball.dy - width * .05,
            width: width * .10,
            height: width * .10,
            child: Transform.rotate(
              angle: (ball.dx - catRoomYarnCenter.dx) / .05,
              child: Image.asset(
                '${catFinalAssetPath}ball.png',
                key: const Key('cat-room-ball'),
              ),
            ),
          );
          final ballLocal = Offset(
            catRigAnchor.dx + (right ? 1 : -1) * (width * ball.dx - x) / unit,
            catRigAnchor.dy + (height * ball.dy - floor) / unit,
          );
          final contactSole = Offset(
            ballLocal.dx - width * .05 / unit,
            ballLocal.dy,
          );
          final focusBall = _behavior.step.focusObject == 'yarn';
          final headAngle = focusBall
              ? (math.atan2(
                          ballLocal.dy - 96,
                          (ballLocal.dx - 233).abs() + 80,
                        ) *
                        .14)
                    .clamp(0.0, .15)
              : behavior == PetRoomBehavior.lookingAround
              ? catRigGazeAngle(_behavior.elapsed)
              : 0.0;
          final rigPainter = _rig == null
              ? null
              : CatGroundedRigPainter(
                  art: _rig!,
                  cycles: cycles,
                  seconds: time,
                  mouth: _mouth,
                  walking: behavior == PetRoomBehavior.walking,
                  audible: _audible,
                  reduced: _reducedMotion,
                  gaitBlend: gaitBlend,
                  seated: _seated,
                  headAngle: headAngle,
                  interactionTime: behavior == PetRoomBehavior.interacting
                      ? _behavior.elapsed
                      : null,
                  ballEdge: contactSole,
                );
          final ballBehind =
              behavior == PetRoomBehavior.interacting ||
              focusBall ||
              _behavior.groundPosition.dy > ball.dy + .04;
          return Stack(
            children: [
              bed,
              chair,
              if (ballBehind) ballWidget,
              if (_assetsReady)
                Positioned(
                  left: x - width * .075,
                  top: height * _behavior.groundPosition.dy - 3,
                  width: width * .15,
                  height: 7,
                  child: CustomPaint(painter: const CatContactShadow(false)),
                ),
              Positioned(
                key: const Key('cat-room-portrait-layer'),
                left: x - height * catRoomPortraitHeight * 183 / 240 / 2,
                top: floor - height * catRoomPortraitHeight,
                width: height * catRoomPortraitHeight * 183 / 240,
                height: height * catRoomPortraitHeight,
                child: Offstage(
                  offstage: widget.enabled && !_assetFailure,
                  child: TickerMode(
                    enabled: !widget.enabled || _assetFailure,
                    child: FittedBox(
                      key: const Key('cat-radio-room-character'),
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: 183,
                        height: 240,
                        child: widget.portrait,
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.enabled && rigPainter != null)
                Positioned(
                  key: const Key('cat-room-action-layer'),
                  left: x - catRigAnchor.dx * unit,
                  top: floor - catRigAnchor.dy * unit,
                  width: catRigSize.width * unit,
                  height: catRigSize.height * unit,
                  child: SizedBox(
                    key: const Key('cat-radio-room-character'),
                    child: Transform.flip(
                      flipX: !right,
                      child: CustomPaint(
                        key: Key(
                          behavior == PetRoomBehavior.walking
                              ? 'cat-room-walking-sprite'
                              : behavior == PetRoomBehavior.interacting
                              ? 'cat-room-yarn-sprite'
                              : behavior == PetRoomBehavior.lookingAround
                              ? 'cat-room-looking-sprite'
                              : _posture == PetRoomPosture.seated
                              ? 'cat-room-seated-sprite'
                              : 'cat-room-standing-sprite',
                        ),
                        painter: rigPainter,
                      ),
                    ),
                  ),
                ),
              if (!ballBehind) ballWidget,
              Positioned.fill(
                key: const Key('cat-room-foreground-layer'),
                child: Image.asset(
                  '${catFinalAssetPath}foreground.png',
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                ),
              ),
              if (_assetsReady)
                Positioned.fill(
                  child: CustomPaint(
                    painter: CatRoomEffects(time, enabled: !_reducedMotion),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
