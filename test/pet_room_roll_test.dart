import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/controllers/pet_room_roll.dart';
import 'package:yorisoi/presentation/controllers/pet_room_behavior_controller.dart';

void main() {
  test(
    'friction, impulse delay and wall rebound keep the ball on the floor',
    () {
      final roll = PetRoomRoll(id: 'ball', velocity: -.31);
      const at = Offset(.15, .68);
      expect(roll.at(at, const Duration(milliseconds: 400)), at);
      final first = roll.at(at, const Duration(milliseconds: 650));
      expect(first.dx, lessThan(at.dx));
      final after = roll.at(at, const Duration(seconds: 5));
      expect(after.dx, greaterThan(at.dx));
      expect(after.dy, at.dy);
      for (var ms = 0; ms < 10000; ms += 20) {
        expect(
          roll.at(at, Duration(milliseconds: ms)).dx,
          inInclusiveRange(.085, .60),
        );
      }
      expect(
        roll.at(at, const Duration(seconds: 20)),
        roll.at(at, const Duration(seconds: 10)),
      );
    },
  );
  test('rolling and rotation position freeze/resume with room time', () {
    final c = PetRoomBehaviorController(
      initialPosition: const Offset(.4, .7),
      objects: const {'ball': Offset(.15, .68)},
      initialRest: const Duration(seconds: 1),
      nextStep: (p) => PetRoomStep(
        behavior: PetRoomBehavior.interacting,
        target: p,
        duration: const Duration(seconds: 6),
        roll: PetRoomRoll(id: 'ball', velocity: -.31),
      ),
    );
    addTearDown(c.dispose);
    c.setActive(true);
    c.advance(const Duration(seconds: 2));
    final ball = c.objectPosition('ball');
    c.setActive(false);
    c.advance(const Duration(hours: 1));
    expect(c.objectPosition('ball'), ball);
    c.setActive(true);
    c.advance(const Duration(milliseconds: 100));
    expect(c.objectPosition('ball'), isNot(ball));
  });
  test('invalid and unknown object parameters are rejected', () {
    expect(() => PetRoomRoll(id: '', velocity: 1), throwsArgumentError);
    expect(
      () => PetRoomRoll(id: 'b', velocity: double.nan),
      throwsArgumentError,
    );
    expect(
      () => PetRoomRoll(id: 'b', velocity: 1, drag: 0),
      throwsArgumentError,
    );
    expect(
      () => PetRoomRoll(id: 'b', velocity: 1, maximum: double.nan),
      throwsArgumentError,
    );
  });
}
