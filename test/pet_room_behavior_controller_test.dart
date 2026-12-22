import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/controllers/pet_room_behavior_controller.dart';

void main() {
  PetRoomBehaviorController controller() => PetRoomBehaviorController(
    initialPosition: const Offset(.4, .7),
    initialRest: const Duration(seconds: 2),
    nextStep: (from) => PetRoomStep(
      behavior: from.dx < .5
          ? PetRoomBehavior.walking
          : PetRoomBehavior.resting,
      target: from.dx < .5 ? const Offset(.7, .7) : from,
      duration: const Duration(seconds: 4),
    ),
  );

  test(
    'clock is externally driven; audio/asset/platform code is not required',
    () {
      final c = controller();
      addTearDown(c.dispose);
      c.advance(const Duration(seconds: 30));
      expect(c.position, const Offset(.4, .7));
      c.setActive(true);
      c.advance(const Duration(seconds: 2));
      expect(c.behavior, PetRoomBehavior.walking);
      c.advance(const Duration(seconds: 2));
      expect(c.position.dx, closeTo(.55, .00001));
      expect(c.position.dy, .7);
      c.advance(const Duration(seconds: 2));
      expect(c.behavior, PetRoomBehavior.resting);
      expect(c.position, const Offset(.7, .7));
    },
  );

  test(
    'suspension freezes position/time and resumes without teleport/catch-up',
    () {
      final c = controller();
      addTearDown(c.dispose);
      c.setActive(true);
      c.advance(const Duration(seconds: 3));
      final position = c.position;
      final elapsed = c.elapsed;
      c.setActive(false);
      expect(c.behavior, PetRoomBehavior.walking);
      c.advance(const Duration(hours: 1));
      expect(c.position, position);
      expect(c.elapsed, elapsed);
      c.setActive(true);
      expect(c.behavior, PetRoomBehavior.walking);
      expect(c.position, position);
      c.advance(const Duration(milliseconds: 100));
      expect(c.position.dx, greaterThan(position.dx));
    },
  );

  test('movement eases in/out and stationary behaviors cannot slide', () {
    final c = controller();
    addTearDown(c.dispose);
    c.setActive(true);
    c.advance(const Duration(seconds: 2));
    c.advance(const Duration(milliseconds: 100));
    final startDistance = c.position.dx - .4;
    c.advance(const Duration(milliseconds: 1800));
    final middleStart = c.position.dx;
    c.advance(const Duration(milliseconds: 100));
    expect(c.position.dx - middleStart, greaterThan(startDistance));
    c.advance(const Duration(seconds: 2));
    final end = c.position;
    c.advance(const Duration(seconds: 1));
    expect(c.position, end);
  });

  test('invalid steps, invalid time and stationary teleport are rejected', () {
    for (final point in [
      const Offset(-.1, .5),
      const Offset(.5, 2),
      Offset(double.nan, .5),
    ]) {
      expect(
        () => PetRoomStep(
          behavior: PetRoomBehavior.walking,
          target: point,
          duration: const Duration(seconds: 1),
        ),
        throwsArgumentError,
      );
    }
    expect(
      () => PetRoomStep(
        behavior: PetRoomBehavior.resting,
        target: Offset.zero,
        duration: Duration.zero,
      ),
      throwsArgumentError,
    );
    final c = controller();
    addTearDown(c.dispose);
    expect(
      () => c.advance(const Duration(milliseconds: -1)),
      throwsArgumentError,
    );
    final invalid = PetRoomBehaviorController(
      initialPosition: const Offset(.5, .5),
      initialRest: const Duration(seconds: 1),
      nextStep: (_) => PetRoomStep(
        behavior: PetRoomBehavior.lookingAround,
        target: Offset.zero,
        duration: const Duration(seconds: 1),
      ),
    );
    addTearDown(invalid.dispose);
    invalid.setActive(true);
    expect(() => invalid.advance(const Duration(seconds: 1)), throwsStateError);
  });

  test('optional Cat ramp keeps steady middle speed and smooth endpoints', () {
    final c = PetRoomBehaviorController(
      initialPosition: const Offset(.2, .86),
      initialRest: const Duration(milliseconds: 1),
      walkingRampFraction: .08,
      nextStep: (from) => PetRoomStep(
        behavior: PetRoomBehavior.walking,
        target: const Offset(.7, .86),
        duration: const Duration(seconds: 10),
      ),
    );
    addTearDown(c.dispose);
    c.setActive(true);
    c.advance(const Duration(milliseconds: 1));
    expect(c.position, const Offset(.2, .86));
    c.advance(const Duration(milliseconds: 100));
    final start = c.position.dx - .2;
    c.advance(const Duration(milliseconds: 1900));
    final before = c.position.dx;
    c.advance(const Duration(milliseconds: 100));
    final middle = c.position.dx - before;
    expect(middle, greaterThan(start));
    c.advance(const Duration(milliseconds: 3000));
    final second = c.position.dx;
    c.advance(const Duration(milliseconds: 100));
    expect(c.position.dx - second, closeTo(middle, .00001));
    c.advance(const Duration(milliseconds: 4800));
    expect(c.position, const Offset(.7, .86));
    expect(c.position.dy, .86);
    expect(
      () => PetRoomBehaviorController(
        initialPosition: Offset.zero,
        nextStep: c.nextStep,
        walkingRampFraction: double.nan,
      ),
      throwsArgumentError,
    );
  });

  test('disposal prevents future frame work and notifications', () {
    final c = controller();
    c.setActive(true);
    var updates = 0;
    c.addListener(() => updates++);
    c.dispose();
    c.advance(const Duration(seconds: 20));
    c.setActive(true);
    expect(updates, 0);
    expect(c.active, false);
  });
}
