import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../../controllers/pet_room_behavior_controller.dart';
import '../../controllers/pet_room_roll.dart';
import 'cat_room_walk_route.dart';
import 'cat_room_design.dart';
import 'cat_room_gait.dart';
import 'cat_grounded_rig.dart';

const catRoomInitialPosition = Offset(.51, catFloorY);
const catRoomSpriteHeight = 190.0;
const catRoomPortraitHeight = .45 * catSceneAspect * catRoomVisualScale;
const catRoomYarnCenter = Offset(225 / 941, .86);
// Contact is calibrated to the same smaller scale used by the drawn Cat.
const catRoomYarnApproach = Offset(
  225 / 941 + .215,
  .86 + 18 * catRoomPortraitHeight / catRigHeight,
);

/// Floor-only small activity blocks. Furniture and jump/sleep artwork stay in
/// the project, but cannot be selected by the Cat's active choreography.
class CatRoomBehaviorPlan {
  CatRoomBehaviorPlan({math.Random? random, Offset Function()? yarnPosition})
    : _random = random ?? math.Random(),
      _yarnPosition = yarnPosition ?? (() => catRoomYarnCenter) {
    _route = CatRoomWalkRoute(random: _random);
  }
  final math.Random _random;
  final Offset Function() _yarnPosition;
  late final CatRoomWalkRoute _route;
  final List<PetRoomStep> _queue = [];
  final List<int> _bag = [];
  bool _first = true;
  int _last = -1;
  bool _facingRight = true;
  bool _seated = true;

  PetRoomStep next(Offset position) {
    if (_queue.isNotEmpty) {
      final step = _queue.removeAt(0);
      _facingRight = step.faceRight ?? _facingRight;
      if (step.posture == PetRoomPosture.seated ||
          step.posture == PetRoomPosture.lowering) {
        _seated = true;
      }
      if (step.posture == PetRoomPosture.standing ||
          step.posture == PetRoomPosture.rising ||
          step.behavior == PetRoomBehavior.walking ||
          step.behavior == PetRoomBehavior.interacting) {
        _seated = false;
      }
      return step;
    }
    if (_first) {
      _first = false;
      final leg = _route.next(position.dx, right: true);
      final to = Offset(leg.targetX, catFloorY);
      _last = 2;
      return _depart(position, to, [
        ..._sitAndRest(to, true),
        _look(to, true, seated: true),
      ]);
    }
    if (_bag.isEmpty) {
      _bag.addAll([0, 1, 2]..shuffle(_random));
      if (_bag.first == _last) _bag.add(_bag.removeAt(0));
    }
    final action = _bag.removeAt(0);
    _last = action;
    if (action == 0) {
      final ball = _yarnPosition();
      // Stand on the roomy side of the ball, leaving room for a visible
      // lift/extension. A boundary rebound is real rolling, never a teleport.
      final right = ball.dx >= .43;
      final to = Offset(
        ball.dx + (right ? -.215 : .215),
        ball.dy + 18 * catRoomPortraitHeight / catRigHeight,
      );
      final roll = PetRoomRoll(
        id: 'yarn',
        velocity: (.10 + _random.nextDouble() * .035) * (right ? 1 : -1),
        delay: catYarnContact,
        minimum: .10,
        maximum: .74,
        drag: .045,
      );
      const interactionDuration = Duration(milliseconds: 4300);
      final finalBall = roll.at(ball, interactionDuration);
      final follow = Offset(finalBall.dx + (right ? -.215 : .215), to.dy);
      final followAway = (follow.dx - to.dx) * (right ? 1 : -1) > .015;
      return _depart(position, to, [
        PetRoomStep(
          behavior: PetRoomBehavior.resting,
          target: to,
          duration: catPlantFeetDuration,
          posture: PetRoomPosture.standing,
          faceRight: right,
          focusObject: 'yarn',
        ),
        PetRoomStep(
          behavior: PetRoomBehavior.interacting,
          target: to,
          duration: interactionDuration,
          faceRight: right,
          focusObject: 'yarn',
          roll: roll,
          posture: PetRoomPosture.standing,
        ),
        _look(
          to,
          right,
          focusObject: 'yarn',
          duration: const Duration(milliseconds: 900),
        ),
        if (followAway) ...[
          PetRoomStep(
            behavior: PetRoomBehavior.resting,
            target: to,
            duration: catGaitReadyDuration,
            posture: PetRoomPosture.standing,
            faceRight: right,
            focusObject: 'yarn',
          ),
          _walk(to, follow, focusObject: 'yarn'),
        ],
        ..._sitAndRest(followAway ? follow : to, right, focusObject: 'yarn'),
      ], focusObject: 'yarn');
    }
    if (action == 2) return _look(position, _facingRight, seated: _seated);
    final leg = _route.next(position.dx, right: position.dx < .5);
    final to = Offset(leg.targetX, catFloorY);
    return _depart(position, to, [..._sitAndRest(to, to.dx >= position.dx)]);
  }

  PetRoomStep _depart(
    Offset from,
    Offset target,
    List<PetRoomStep> after, {
    String? focusObject,
  }) {
    _facingRight = target.dx >= from.dx;
    final rise = _seated;
    _seated = false;
    _queue.addAll([
      if (rise)
        PetRoomStep(
          behavior: PetRoomBehavior.resting,
          target: from,
          duration: catGaitReadyDuration,
          faceRight: _facingRight,
          posture: PetRoomPosture.standing,
          focusObject: focusObject,
        ),
      _walk(from, target, focusObject: focusObject),
      ...after,
    ]);
    return PetRoomStep(
      behavior: PetRoomBehavior.resting,
      target: from,
      duration: rise ? catStandTransition : catGaitReadyDuration,
      faceRight: _facingRight,
      focusObject: focusObject,
      posture: rise ? PetRoomPosture.rising : PetRoomPosture.standing,
    );
  }

  List<PetRoomStep> _sitAndRest(Offset at, bool right, {String? focusObject}) =>
      [
        PetRoomStep(
          behavior: PetRoomBehavior.resting,
          target: at,
          duration: catPlantFeetDuration,
          faceRight: right,
          focusObject: focusObject,
          posture: PetRoomPosture.standing,
        ),
        PetRoomStep(
          behavior: PetRoomBehavior.resting,
          target: at,
          duration: catSitTransition,
          faceRight: right,
          focusObject: focusObject,
          posture: PetRoomPosture.lowering,
        ),
        PetRoomStep(
          behavior: PetRoomBehavior.resting,
          target: at,
          duration: Duration(milliseconds: 900 + _random.nextInt(500)),
          faceRight: right,
          focusObject: focusObject,
          posture: PetRoomPosture.seated,
        ),
      ];
  PetRoomStep _look(
    Offset at,
    bool right, {
    String? focusObject,
    bool seated = false,
    Duration duration = const Duration(milliseconds: 3200),
  }) => PetRoomStep(
    behavior: PetRoomBehavior.lookingAround,
    target: at,
    faceRight: right,
    focusObject: focusObject,
    duration: duration,
    posture: seated ? PetRoomPosture.seated : PetRoomPosture.standing,
  );
  PetRoomStep _walk(Offset from, Offset target, {String? focusObject}) =>
      PetRoomStep(
        behavior: PetRoomBehavior.walking,
        posture: PetRoomPosture.standing,
        target: target,
        faceRight: target.dx >= from.dx,
        focusObject: focusObject,
        duration: Duration(
          milliseconds: math.max(
            750,
            ((target - from).distance /
                    (catWalkSpeed * (1 - catWalkRamp)) *
                    1000)
                .round(),
          ),
        ),
      );
}
