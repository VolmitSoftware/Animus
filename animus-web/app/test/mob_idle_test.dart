import 'dart:math' as math;

import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/mc/npc/mob_idle.dart';
import 'package:animus_editor/mc/npc/mob_pose.dart';
import 'package:animus_editor/mc/rigs/mc_baby_bodies.dart';
import 'package:animus_editor/mc/rigs/mc_mob_bodies.dart';
import 'package:animus_editor/mc/rigs/mc_mob_body.dart';
import 'package:animus_editor/mc/rigs/mc_mob_textures.dart';
import 'package:animus_editor/mc/rigs/mc_rig.dart';
import 'package:animus_editor/mc/rigs/mc_vanilla_layers.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

Matcher _near(Vector3 wanted, [double within = 0.002]) => predicate<Vector3>((Vector3 is_) => (is_ - wanted).length < within, 'about $wanted');

void main() {
  test('should start every idle from the pose that the client gives a mob of age 0', () {
    int moving = 0;
    for (final String type in mcMobBodyTypes) {
      // The client starts these two later than at age 0.
      if (type == 'minecraft:breeze' || type == 'minecraft:parrot') continue;
      final MobIdle idle = mcMobIdle(type, const <String, Object?>{}, 0);
      if (idle.turns.isEmpty && idle.moves.isEmpty) continue;
      moving++;
      for (final McMobBody body in <McMobBody>[mcMobBody(type, const <String, Object?>{})!, ?mcBabyBody(type, const <String, Object?>{})]) {
        for (final McMobLayer layer in body.layers) {
          final McRig rig = mcVanilla.rig(layer.layer)!;
          for (final McRigPart part in rig.allParts) {
            if (idle.moves[part.name] case final Vector3 move) expect(move, _near(Vector3.zero), reason: '$type ${part.name}');
            if (idle.turns[part.name] case final Vector3 turn) {
              if (layer.layer.startsWith('bee_baby') && part.name.endsWith('wing')) continue;
              expect(turn, _near(part.rotationDeg), reason: '$type ${layer.layer} ${part.name}');
            }
          }
        }
      }
    }
    expect(moving, 17);
  });

  test('should name parts that the layers have', () {
    for (final String type in mcMobBodyTypes) {
      final MobIdle idle = mcMobIdle(type, const <String, Object?>{}, 7);
      if (idle.turns.isEmpty && idle.moves.isEmpty || type == 'minecraft:pufferfish' || type == 'minecraft:strider') continue;
      final Set<String> parts = <String>{
        for (final McMobLayer layer in mcMobBody(type, const <String, Object?>{})!.layers) ...mcVanilla.rig(layer.layer)!.allParts.map((McRigPart part) => part.name),
      };
      expect(parts, containsAll(<String>{...idle.turns.keys, ...idle.moves.keys}), reason: type);
    }
  });

  test('should beat, bob and turn by the client numbers', () {
    expect(mcMobIdle('minecraft:bat', const <String, Object?>{}, 12.5).turns['right_wing'], _near(const Vector3(0, -55, 0)));
    expect(mcMobIdle('minecraft:bat', const <String, Object?>{}, 12.5).turns['left_wing'], _near(const Vector3(0, 55, 0)));
    expect(mcMobIdle('minecraft:blaze', const <String, Object?>{}, 10).moves['part0']!.x, closeTo(-18, 0.001), reason: 'half a turn');
    expect(mcMobIdle('minecraft:breeze', const <String, Object?>{}, 20).moves['head'], _near(const Vector3(0, -1, 0)));
    expect(mcMobIdle('minecraft:wither', const <String, Object?>{}, 10 * math.pi).turns['ribcage'], _near(const Vector3(2.7, 0, 0)));
  });

  test('should lift and turn the lid of a shulker that peeks', () {
    Vector3 lid(int peek) => mcMobIdle('minecraft:shulker', <String, Object?>{'peek': peek}, 0).moves['lid']!;
    expect(lid(0), _near(Vector3.zero));
    expect(lid(50), _near(const Vector3(0, -8, 0)));
    expect(lid(100), _near(const Vector3(0, -16, 0)));
    expect(mcMobIdle('minecraft:shulker', const <String, Object?>{'peek': 100}, 0).turns['lid'], _near(const Vector3(0, 360, 0)));
    expect(mcMobIdle('minecraft:shulker', const <String, Object?>{'peek': 30}, 0).turns['lid'], _near(Vector3.zero));
  });

  test('should hold an angry bee straight and raise the arms of an allay that carries something', () {
    expect(mcMobIdle('minecraft:bee', const <String, Object?>{'angry': true}, 5).turns['bone'], _near(Vector3.zero));
    expect(mcMobIdle('minecraft:allay', const <String, Object?>{}, 0, holds: true).turns['right_arm'], _near(const Vector3(-60, 16, 25)));
  });

  test('should lift the nose of a witch over what it holds', () {
    final Vector3 rest = mcVanilla.rig('witch#main')!.part('nose')!.pivot;
    expect(rest + mcMobIdle('minecraft:witch', const <String, Object?>{}, 0, holds: true).moves['nose']!, _near(const Vector3(0, 1, -1.5)));
    expect(mcMobIdle('minecraft:witch', const <String, Object?>{}, 0).moves, isEmpty);
  });

  test('should keep what a pose turns and still move the rest', () {
    final McRig rig = mcMobRig('bat#main', scale: 1);
    final McRigPose rest = mcMobPose('bat#main', const <String>['resting']);
    final McRigPose later = mcMobMotion('minecraft:bat', rig, rest, const BodyMotion(), 3);
    expect(later.partRotationsDeg['left_wing'], rest.partRotationsDeg['left_wing']);
    expect(later.partOffsetsPx, rest.partOffsetsPx);
  });

  test('should rock a standing warden', () {
    final McRig rig = mcMobRig('warden#main', scale: 1);
    McRigPose at(double time) => mcMobMotion('minecraft:warden', rig, McRigPose.rest, const BodyMotion(), time);
    expect(at(0).partRotationsDeg['head'], _near(rig.part('head')!.rotationDeg));
    expect(at(5 * math.pi).partRotationsDeg['head'], _near(const Vector3(0.06 * 180 / math.pi, 0, 0)));
    expect(at(5 * math.pi).partRotationsDeg['body'], _near(const Vector3(0, 0, 0.025 * 180 / math.pi)));
  });

  test('should walk a turtle on its flippers', () {
    final McRig rig = mcMobRig('turtle#main', scale: 1);
    final McRigPose step = mcMobMotion('minecraft:turtle', rig, McRigPose.rest, const BodyMotion(walkSpeed: 0.1), 0);
    expect(step.partRotationsDeg['left_front_leg'], _near(const Vector3(0, 0.8 * 180 / math.pi, 0)));
    expect(step.partRotationsDeg['right_hind_leg'], _near(const Vector3(0, -0.3 * 180 / math.pi, 0)));
  });
}
