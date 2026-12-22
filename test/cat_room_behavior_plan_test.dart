import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/controllers/pet_room_behavior_controller.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_behavior_plan.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_design.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_gait.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';

void main() {
  test(
    'floor-only varied plan never jumps, climbs, sleeps or lands on furniture',
    () {
      for (var seed = 0; seed < 12; seed++) {
        late PetRoomBehaviorController c;
        final plan = CatRoomBehaviorPlan(
          random: Random(seed),
          yarnPosition: () => c.objectPosition('yarn'),
        );
        c = PetRoomBehaviorController(
          initialPosition: catRoomInitialPosition,
          nextStep: plan.next,
          walkingRampFraction: catWalkRamp,
          objects: const {'yarn': catRoomYarnCenter},
        );
        c.setActive(true);
        final actions = <PetRoomBehavior>{};
        final restingPlaces = <double>{};
        var left = false, right = false;
        var rolls = 0;
        for (var i = 0; i < 100; i++) {
          c.advance(c.step.duration - c.elapsed);
          actions.add(c.behavior);
          expect(c.behavior, isNot(PetRoomBehavior.jumping));
          expect(c.behavior, isNot(PetRoomBehavior.sleeping));
          expect(c.step.jumpHeight, 0);
          expect(
            c.step.target.dy,
            inInclusiveRange(catFloorY, catFloorY + .04),
          );
          expect(c.position.dx, inInclusiveRange(.1, .8));
          if (c.behavior == PetRoomBehavior.walking) {
            left |= c.step.target.dx < c.from.dx;
            right |= c.step.target.dx > c.from.dx;
          }
          if (c.behavior == PetRoomBehavior.resting) {
            restingPlaces.add(c.position.dx);
            if (c.step.posture == PetRoomPosture.seated) {
              expect(c.step.duration.inMilliseconds, lessThanOrEqualTo(1400));
            } else {
              expect(c.step.duration.inMilliseconds, lessThanOrEqualTo(1500));
            }
          }
          if (c.step.roll != null) rolls++;
        }
        expect(actions, {
          PetRoomBehavior.walking,
          PetRoomBehavior.resting,
          PetRoomBehavior.lookingAround,
          PetRoomBehavior.interacting,
        });
        expect(left && right, true);
        expect(restingPlaces.length, greaterThan(5));
        expect(rolls, greaterThan(3));
        c.dispose();
      }
    },
  );

  test('ball staging leaves reach space and rolling remains inside physical bounds', () {
    for (final x in [catRoomYarnCenter.dx, .64]) {
      final plan = CatRoomBehaviorPlan(
        random: Random(1),
        yarnPosition: () => Offset(x, catRoomYarnCenter.dy),
      );
      var position = catRoomInitialPosition;
      PetRoomStep? interaction;
      for (var i = 0; i < 20; i++) {
        final step = plan.next(position);
        position = step.target;
        if (step.roll != null) {
          interaction = step;
          break;
        }
      }
      expect(interaction, isNotNull);
      final roll = interaction!.roll!;
      expect(roll.delay, catYarnContact);
      expect(roll.at(Offset(x, .86), catYarnContact), Offset(x, .86));
      expect(
        roll
            .at(
              Offset(x, .86),
              catYarnContact + const Duration(milliseconds: 10),
            )
            .dx,
        isNot(x),
      );
      expect(interaction.focusObject, 'yarn');
      expect(roll.velocity.sign, x < .43 ? -1 : 1);
      expect(interaction.target.dx, inInclusiveRange(.1, .8));
      expect(roll.at(Offset(x, .86), const Duration(seconds: 2)).dx, isNot(x));
    }
  });
  test('tracking follows an escaping ball but waits when a rebound brings it closer', () {
    for (final ballX in [.15, .25, .50, .70]) {
      final plan = CatRoomBehaviorPlan(
        random: Random(2),
        yarnPosition: () => Offset(ballX, .86),
      );
      var at = catRoomInitialPosition;
      var tracking = false;
      var pushRight = false;
      var follows = 0;
      for (var i = 0; i < 70; i++) {
        final step = plan.next(at);
        if (step.roll != null) {
          tracking = true;
          pushRight = step.faceRight!;
        }
        if (tracking && step.behavior == PetRoomBehavior.walking) {
          expect(step.faceRight, pushRight);
          expect(
            (step.target.dx - at.dx) * (pushRight ? 1 : -1),
            greaterThan(0),
          );
          follows++;
        }
        if (tracking &&
            step.behavior == PetRoomBehavior.resting &&
            step.posture == PetRoomPosture.lowering) {
          tracking = false;
        }
        at = step.target;
      }
      if (ballX == .50) expect(follows, greaterThan(0));
      if (ballX == .70) expect(follows, 0);
    }
  });
}
