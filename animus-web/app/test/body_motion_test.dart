import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/walk_state.dart';
import 'package:animus_editor/mc/npc/npc_look.dart' show NpcPose;
import 'package:test/test.dart';

void main() {
  group('BodyMotion', () {
    test('should turn the head with the body when no head yaw is given', () {
      expect(const BodyMotion(bodyYaw: 40).headYaw, 40);
      expect(const BodyMotion(bodyYaw: 40, headYaw: 10).headYaw, 10);
    });

    test('should end a swing, a use and a speech when null is given', () {
      const BodyMotion busy = BodyMotion(swing: ArmSwing(.5), using: ItemUse(3), speech: 'Hello', hurt: 4, pose: NpcPose.sitting);
      expect(busy.copyWith(hurt: 0), const BodyMotion(swing: ArmSwing(.5), using: ItemUse(3), speech: 'Hello', pose: NpcPose.sitting));
      expect(busy.copyWith(swing: null, using: null, speech: null), const BodyMotion(hurt: 4, pose: NpcPose.sitting));
    });

    test('should be equal when every value is', () {
      expect(const BodyMotion(place: Place(1, 2, 3), walkPhase: 2).hashCode, const BodyMotion(place: Place(1, 2, 3), walkPhase: 2).hashCode);
      expect(const BodyMotion(gait: Gait.sprinting), isNot(const BodyMotion()));
    });
  });

  test('should wrap angles to -180 up to 180 as the server does', () {
    expect(<double>[180, -180, 540, 190, -190, 0, 359].map(wrapDegrees), <double>[-180, -180, -180, -170, 170, 0, -1]);
  });

  group('WalkState', () {
    const WalkStep south = WalkStep(dz: .2, facing: 0);

    test('should bring the legs up to speed by 0.4 of the way in every tick', () {
      WalkState state = const WalkState.standing(0);
      final List<double> speeds = <double>[];
      for (int tick = 0; tick < 4; tick++) {
        state = state.next(south, mob: false);
        speeds.add(state.speed);
      }
      expect(speeds[0], closeTo(.32, 1e-9));
      expect(speeds[1], closeTo(.512, 1e-9));
      expect(speeds[3], closeTo(.69632, 1e-9));
      expect(state.position, closeTo(.32 + .512 + .6272 + .69632, 1e-9));
      expect(state.phase(partial: .5), closeTo(state.position - .69632 / 2, 1e-9));
      expect(state.phase(baby: true), closeTo(state.position * 3, 1e-9));
      expect(state.strength(partial: 0), closeTo(.6272, 1e-9));
    });

    test('should never swing the legs wider than full speed', () {
      expect(const WalkState.standing(0).hit().next(const WalkStep(facing: 0), mob: false).strength(partial: 0), 1);
    });

    test('should rest the legs of a carried body', () {
      final WalkState riding = const WalkState(bodyYaw: 0, position: 9, speed: 1).next(const WalkStep(dz: 1, facing: 0, carried: true), mob: false);
      expect((riding.position, riding.speed, riding.strength(partial: 0)), (0, 0, 0));
    });

    test('should turn the body of a player by 0.3 of the way, at most 50 degrees behind', () {
      final WalkState east = const WalkState.standing(0).next(const WalkStep(dx: .2, facing: -40), mob: false);
      expect(east.bodyYaw, closeTo(-27, 1e-9));
      expect(const WalkState.standing(0).next(const WalkStep(facing: 90), mob: false).bodyYaw, closeTo(40, 1e-9));
      expect(const WalkState.standing(0).next(const WalkStep(facing: 30), mob: false).bodyYaw, 0);
      expect(const WalkState.standing(0).next(const WalkStep(facing: 30, swinging: true), mob: false).bodyYaw, closeTo(9, 1e-9));
    });

    test('should keep a player facing forward when he walks backwards', () {
      expect(const WalkState.standing(0).next(const WalkStep(dz: -.2, facing: 0), mob: false).bodyYaw, closeTo(0, 1e-9));
    });

    test('should turn a walking mob at once and hold its head within 75 degrees', () {
      final WalkState mob = const WalkState.standing(0).next(const WalkStep(dx: .1, facing: -90, head: 40), mob: true);
      expect((mob.bodyYaw, mob.headYaw), (-90, -15));
    });

    test('should turn a standing mob after its head, then slowly to the front', () {
      const WalkStep looking = WalkStep(facing: 0, head: 100);
      WalkState mob = const WalkState.standing(0).next(looking, mob: true);
      expect(mob.bodyYaw, 25);
      for (int tick = 0; tick < 10; tick++) {
        mob = mob.next(looking, mob: true);
      }
      expect(mob.bodyYaw, 25);
      mob = mob.next(looking, mob: true);
      expect(mob.bodyYaw, closeTo(100 - 75 * .9, 1e-9));
      for (int tick = 0; tick < 12; tick++) {
        mob = mob.next(looking, mob: true);
      }
      expect(mob.bodyYaw, 100);
    });
  });

  test('should give the same state for a tick in whatever order ticks are asked', () {
    WalkState next(WalkState before, int tick) => before.next(WalkStep(dx: tick % 90 < 40 ? .1 : 0, dz: .15, facing: tick * 3.0), mob: false);
    final TickTrack<WalkState> once = TickTrack<WalkState>(const WalkState.standing(0), next);
    final TickTrack<WalkState> jumping = TickTrack<WalkState>(const WalkState.standing(0), next);
    jumping.at(400);
    for (final int tick in <int>[130, 3, 128, 129, 399, 64, 0]) {
      final TickTrack<WalkState> fresh = TickTrack<WalkState>(const WalkState.standing(0), next);
      expect(jumping.at(tick).position, fresh.at(tick).position, reason: '$tick');
      expect(jumping.at(tick).bodyYaw, fresh.at(tick).bodyYaw, reason: '$tick');
    }
    for (int tick = 0; tick <= 400; tick++) {
      once.at(tick);
    }
    expect(once.at(400).position, jumping.at(400).position);
  });
}
