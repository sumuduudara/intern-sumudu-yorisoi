import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'cat_room_walker.dart';
import 'cat_room_effects.dart';
import 'cat_room_design.dart';
import '../../../development/speech_envelope.dart';
import 'story_list_design.dart';

const catRoomBackgroundAsset = '${catFinalAssetPath}background.png';

/// Responsive portrait composition: clean room, independently animated layers,
/// foreground navigation and a real rounded player (never baked-in UI).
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
  final bool walkingEnabled;
  final SpeechEnvelope? envelope;
  final Stream<Duration>? positions;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final sceneHeight = constraints.maxWidth / catSceneAspect;
        final panelHeight = math.max(
          272.0,
          constraints.maxHeight - sceneHeight - 30,
        );
        return SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(
                height: sceneHeight,
                width: double.infinity,
                child: Stack(
                  key: const Key('cat-radio-room-scene'),
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: Image.asset(
                          catRoomBackgroundAsset,
                          key: const Key('cat-radio-room-background'),
                          fit: BoxFit.fill,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CatRoomWalker(
                        portrait: portrait,
                        envelope: envelope,
                        positions: positions,
                        playerStates: playerStates,
                        initialPlayerState: initialPlayerState,
                        enabled: walkingEnabled,
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(
                            begin: 0,
                            end: MediaQuery.disableAnimationsOf(context)
                                ? 0
                                : 3600,
                          ),
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(hours: 1),
                          builder: (context, seconds, child) {
                            return CustomPaint(
                              painter: CatRoomEffects(
                                seconds,
                                enabled: !MediaQuery.disableAnimationsOf(
                                  context,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Positioned(
                      right: 22,
                      top: sceneHeight * .245,
                      child: StreamBuilder<PlayerState>(
                        stream: playerStates,
                        initialData: initialPlayerState,
                        builder: (context, snapshot) {
                          final active =
                              snapshot.data?.playing == true &&
                              snapshot.data?.processingState ==
                                  ProcessingState.ready;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 800),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFFE9789C)
                                  : const Color(0xFF75636F),
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                if (active)
                                  const BoxShadow(
                                    color: Color(0x99FF80AB),
                                    blurRadius: 16,
                                    spreadRadius: 3,
                                  ),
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
                      ),
                    ),
                    Positioned(left: 14, right: 14, top: 12, child: navigation),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: sceneHeight * .175,
                      child: Text(
                        'Pet Radio',
                        textAlign: TextAlign.center,
                        style: storyText(
                          26,
                          color: catInk,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: panelHeight),
                  child: controls,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
