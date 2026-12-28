import 'package:animus_editor/logic/motion/walk_state.dart';
import 'package:animus_editor/mc/npc/walk_in_place.dart';
import 'package:test/test.dart';

void main() {
  test('should move the legs as the client adds them up', () {
    WalkState state = const WalkState.standing(0);
    for (int tick = 1; tick <= 30; tick++) {
      state = state.next(WalkStep(dz: tick <= 20 ? walkPace : 0, facing: 0), mob: false);
      final ({double phase, double speed}) legs = walkInPlace(tick.toDouble(), until: 20);
      expect(legs.phase, closeTo(state.phase(), 1e-9), reason: 'tick $tick');
      expect(legs.speed, closeTo(state.strength(), 1e-9), reason: 'tick $tick');
    }
  });

  test('should stand at the start and go on for ever without an end', () {
    expect(walkInPlace(0), (phase: 0.0, speed: 0.0));
    expect(walkInPlace(10000).speed, closeTo(4 * walkPace, 1e-9));
  });
}
