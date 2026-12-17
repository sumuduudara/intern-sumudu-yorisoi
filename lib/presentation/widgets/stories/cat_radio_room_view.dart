import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'cat_room_effects.dart';
import 'cat_room_design.dart';
import '../../../development/speech_envelope.dart';
import 'story_list_design.dart';

const catRoomBackgroundAsset =
    'assets/images/story_list/cat_room_background.png';

/// Like the garden rooms, one background fills the entire playback surface.
/// The foreground flows normally; no translated card, cropped paws or dead space.
class CatRadioRoomView extends StatelessWidget {
  const CatRadioRoomView({
    super.key,
    required this.navigation,
    required this.portrait,
    required this.controls,
    this.playerStates,
    this.initialPlayerState,
    this.walkingEnabled = false,
    this.envelope,
    this.positions,
  });
  final Widget navigation, portrait, controls;
  final Stream<PlayerState>? playerStates;
  final PlayerState? initialPlayerState;
  // Retained API compatibility; the production composition is seated only.
  final bool walkingEnabled;
  final SpeechEnvelope? envelope;
  final Stream<Duration>? positions;

  @override
  Widget build(BuildContext context) => Stack(
    key: const Key('cat-radio-room-scene'),
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: Image.asset(
            catRoomBackgroundAsset,
            key: const Key('cat-radio-room-background'),
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
      ),
      const Positioned.fill(child: _CatRoomAmbience()),
      SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 800;
            final inset = compact ? 16.0 : 20.0;
            final vertical = compact ? 12.0 : 16.0;
            final catWidth = constraints.maxWidth * .36;
            final catHeight = catWidth * 240 / 183;
            // IntrinsicHeight lets Expanded use spare room at normal sizes,
            // while preserving readable controls/scrolling on short or zoomed UI.
            return SingleChildScrollView(
              key: const Key('cat-room-scroll'),
              padding: EdgeInsets.symmetric(
                horizontal: inset,
                vertical: vertical,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      (constraints.maxHeight < 640
                          ? 640
                          : constraints.maxHeight) -
                      vertical * 2,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      navigation,
                      SizedBox(height: compact ? 8 : 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Text(
                            'Pet Radio',
                            style: storyText(
                              26,
                              color: catInk,
                              weight: FontWeight.w700,
                            ),
                          ),
                          _onAir(),
                        ],
                      ),
                      Expanded(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: catHeight + 16,
                          ),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: SizedBox(
                              key: const Key('cat-room-portrait-layer'),
                              width: catWidth,
                              height: catHeight,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  const Positioned.fill(
                                    child: CustomPaint(
                                      key: Key('cat-seated-contact-shadow'),
                                      painter: CatSeatedContactShadow(),
                                    ),
                                  ),
                                  Positioned.fill(
                                    child: FittedBox(
                                      key: const Key(
                                        'cat-radio-room-character',
                                      ),
                                      fit: BoxFit.contain,
                                      child: SizedBox(
                                        width: 183,
                                        height: 240,
                                        child: portrait,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      controls,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );

  Widget _onAir() => StreamBuilder<PlayerState>(
    stream: playerStates,
    initialData: initialPlayerState,
    builder: (context, snapshot) {
      final active =
          snapshot.data?.playing == true &&
          snapshot.data?.processingState == ProcessingState.ready;
      return AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 800),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFE9789C) : const Color(0xFF75636F),
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            if (active)
              const BoxShadow(color: Color(0x55E8A1B0), blurRadius: 12),
          ],
        ),
        child: const Text(
          'ON AIR',
          style: TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
      );
    },
  );
}

class _CatRoomAmbience extends StatefulWidget {
  const _CatRoomAmbience();
  @override
  State<_CatRoomAmbience> createState() => _CatRoomAmbienceState();
}

class _CatRoomAmbienceState extends State<_CatRoomAmbience>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();
  void _sync() => syncCatRoomAnimation(context, _clock);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) => CustomPaint(
          painter: CatRoomEffects(
            _clock.value * 60,
            enabled: !MediaQuery.disableAnimationsOf(context),
          ),
        ),
      ),
    ),
  );
}

/// Both seated portrait and ambient effects retain their phase while hidden.
/// Stopping explicitly avoids a muted ticker jumping ahead on resume.
void syncCatRoomAnimation(
  BuildContext context,
  AnimationController controller,
) {
  final lifecycle = WidgetsBinding.instance.lifecycleState;
  final visible = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  if (!visible ||
      MediaQuery.disableAnimationsOf(context) ||
      !TickerMode.valuesOf(context).enabled) {
    controller.stop();
  } else if (!controller.isAnimating) {
    controller.repeat();
  }
}
