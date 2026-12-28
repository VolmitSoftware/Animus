import 'dart:math' as math;

import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_pose.dart';
import 'package:animus_editor/mc/rigs/mc_dragon_rig.dart';
import 'package:animus_editor/mc/rigs/mc_armor_stand_rig.dart';
import 'package:animus_editor/mc/rigs/mc_player_rig.dart';
import 'package:animus_editor/mc/rigs/mc_rig.dart';
import 'package:animus_editor/mc/rigs/mc_rig_mesher.dart';
import 'package:animus_editor/mc/rigs/mc_rigs.dart';
import 'package:animus_editor/mc/rigs/mc_vanilla_layers.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

/// The box round [rig] in rig space, with [frame] around it.
Bounds3 boxOf(McRig rig, [McRigPose pose = McRigPose.rest, Matrix4? frame]) {
  final Matrix4 world = frame == null ? mcRigModelToWorld(rig) : frame * mcRigModelToWorld(rig);
  final Map<String, Matrix4> places = mcRigPartMatrices(rig, pose);
  Bounds3? all;
  for (final McRigPart part in rig.allParts) {
    final Matrix4? at = places[part.name];
    if (at == null || part.boxes.isEmpty) continue;
    final Matrix4 to = world * at;
    final Mesh mesh = mcRigPartMesh(rig, part);
    // Corner by corner: the box of a turned box is larger than what it holds.
    for (int quad = 0; quad < mesh.quadCount; quad++) {
      for (int corner = 0; corner < 4; corner++) {
        final Vector3 point = to.apply(mesh.corner(quad, corner));
        final Bounds3 one = Bounds3(point, point);
        all = all?.union(one) ?? one;
      }
    }
  }
  return all!;
}

void expectVec(Vector3 actual, Vector3 expected, {double within = 1e-6}) => expect((actual - expected).length, lessThan(within), reason: '$actual vs $expected');

McRigPose poseOf(NpcPose pose, {ArmHold right = ArmHold.empty, ArmHold left = ArmHold.empty}) => mcHumanoidPose(BodyMotion(pose: pose), 0, right: right, left: left);

Matrix4 frameOf(NpcPose pose, {double yaw = 0}) => mcBodyFrame(BodyMotion(pose: pose, bodyYaw: yaw), 0);

void main() {
  group('rig space', () {
    test('model space maps to feet at the origin, Y up, facing +Z', () {
      final McRig rig = mcPlayerRig(slim: false);
      final Matrix4 toWorld = mcRigModelToWorld(rig);
      expectVec(toWorld.apply(const Vector3(0, 1.5, 0)), Vector3.zero);
      expectVec(toWorld.apply(Vector3.zero), const Vector3(0, 1.5 * 0.9375, 0));
      // Model -Z is the face; it ends up toward +Z.
      expect(toWorld.apply(const Vector3(0, 0, -1)).z, greaterThan(0));
    });

    test('the standing player is 1.875 blocks to the top of the head', () {
      final Bounds3(min: Vector3 lo, max: Vector3 hi) = boxOf(mcPlayerRig(slim: false));
      // The trousers go a quarter of a pixel into the ground.
      expect(lo.y, closeTo(-0.25 / 16 * 0.9375, 1e-6));
      // Hat: head top at -8 px, inflated 0.5, at 0.9375 scale.
      expect(hi.y, closeTo((24 + 8.5) / 16 * 0.9375, 1e-6));
      expect(hi.x, closeTo(-lo.x, 1e-6));
    });

    test('slim arms are a pixel narrower', () {
      expect(boxOf(mcPlayerRig(slim: true)).min.x - boxOf(mcPlayerRig(slim: false)).min.x, closeTo(1 / 16 * 0.9375, 1e-6));
    });

    test('a hidden part hides everything under it', () {
      final McRig rig = mcVanilla.rig('frog#main')!;
      final Map<String, Matrix4> all = mcRigPartMatrices(rig, McRigPose.rest);
      final Map<String, Matrix4> headless = mcRigPartMatrices(rig, const McRigPose(hidden: <String>{'head'}));
      expect(all.keys, containsAll(<String>['head', 'eyes', 'left_eye']));
      expect(headless.keys, isNot(contains('left_eye')));
      expect(headless.keys, contains('body'));
    });

    test('pose rotations replace the rest rotation and offsets move the pivot', () {
      final McRig rig = mcVanilla.rig('horse#main')!;
      final Matrix4 rest = mcRigPartMatrices(rig, McRigPose.rest)['head_parts']!;
      final Matrix4 level = mcRigPartMatrices(rig, const McRigPose(partRotationsDeg: <String, Vector3>{'head_parts': Vector3.zero}))['head_parts']!;
      // The rest pose tips the neck 30 degrees; replacing it stands it upright.
      final Vector3 neck = rest.translation;
      expect(rest.apply(const Vector3(0, -1, 0)).z, lessThan(neck.z - 0.1));
      expectVec(level.apply(const Vector3(0, -1, 0)), neck - const Vector3(0, 1.1, 0));
      final Matrix4 moved = mcRigPartMatrices(rig, const McRigPose(partOffsetsPx: <String, Vector3>{'body': Vector3(0, 16, 0)}))['body']!;
      expectVec(moved.translation - mcRigPartMatrices(rig, McRigPose.rest)['body']!.translation, const Vector3(0, 1.1, 0));
    });

    test('every body drawn by hand has a rig and a texture, and stands on the ground', () {
      for (final String type in mcBodyTypes) {
        final McRig rig = mcBodyRig(type)!;
        expect(mcBodyTexture(type), isNotNull, reason: type);
        final Bounds3(min: Vector3 lo, max: Vector3 hi) = boxOf(rig);
        if (type != 'minecraft:ender_dragon') expect(lo.y, closeTo(0, 0.08), reason: type);
        expect(hi.y, greaterThan(0.2), reason: type);
      }
      expect(mcBodyRig('minecraft:zombie'), isNull);
    });

    test('the horse is the client size: 1.1 scale, feet on the ground', () {
      final Bounds3(min: Vector3 lo, max: Vector3 hi) = boxOf(mcVanilla.rig('horse#main')!);
      expect(lo.y, closeTo(0, 0.002));
      expect(hi.z - lo.z, greaterThan(1.8));
    });

    test('the small armor stand keeps its feet down and is half size', () {
      final Bounds3 big = boxOf(mcArmorStandRig()), small = boxOf(mcSmallTransform(mcArmorStandRig()));
      expect(big.min.y, closeTo(0, 1e-6));
      expect(small.min.y, closeTo(0, 1e-6));
      expect(small.max.y, lessThan(big.max.y * 0.6));
    });

    test('the dragon neck chain ends where the head sits', () {
      final McRig rig = mcEnderDragonRig();
      final McRigPart neck4 = rig.part('neck4')!;
      final McRigPart head = rig.part('head')!;
      final double xRot = math.cos(4 * 0.45) * 0.15;
      expect(head.pivot.z, closeTo(neck4.pivot.z - math.cos(xRot) * 10, 1e-9));
      expect(head.pivot.y, closeTo(neck4.pivot.y + math.sin(xRot) * 10, 1e-9));
      expect(rig.part('tail11')!.pivot.z, greaterThan(rig.part('tail0')!.pivot.z + 100));
    });

    test('armour layers ride the body pivots and inflate by slot', () {
      final McRig legs = mcHumanoidArmorRig(McArmorLayer.legs);
      final McRig feet = mcHumanoidArmorRig(McArmorLayer.feet);
      expect(legs.part('body'), isNotNull);
      expect(feet.part('body'), isNull);
      expect(legs.part('right_leg')!.boxes.single.inflate, closeTo(0.4, 1e-9));
      expect(feet.part('right_leg')!.boxes.single.inflate, closeTo(0.9, 1e-9));
      final McRig stand = mcHumanoidArmorRig(McArmorLayer.head, scale: 1, headPivotY: 1);
      expect(stand.part('head')!.pivot, const Vector3(0, 1, 0));
      expect(stand.part('head')!.boxes.last.inflate, 1.5);
    });
  });

  group('poses', () {
    test('sneaking crouches the body and drops two pixels', () {
      final McRigPose pose = poseOf(NpcPose.sneaking);
      expect(pose.partRotationsDeg['body']!.x, closeTo(0.5 * 180 / math.pi, 1e-9));
      expect(pose.partOffsetsPx['head'], const Vector3(0, 4.2, 0));
      expectVec(frameOf(NpcPose.sneaking).apply(Vector3.zero), const Vector3(0, -2 / 16, 0));
      expect(mcPoseHeight(NpcPose.sneaking), 1.5);
    });

    test('sitting folds the legs', () => expect(poseOf(NpcPose.sitting).partRotationsDeg['right_leg']!.x, closeTo(-81, 0.01)));

    test('swimming lays the body face down along its facing', () {
      final Matrix4 at = frameOf(NpcPose.swimming) * mcRigModelToWorld(mcPlayerRig(slim: false));
      final Vector3 feet = at.apply(const Vector3(0, 1.5, 0)), crown = at.apply(const Vector3(0, -0.5, 0));
      // The head points forward (+Z), the body lies low.
      expect(crown.z, greaterThan(feet.z + 1));
      expect((crown.y - feet.y).abs(), lessThan(0.2));
      expect(mcPoseHeight(NpcPose.swimming), 0.6);
    });

    test('crawling lies as swimming does, a bellyflop lower, a spin upright', () {
      expect(poseOf(NpcPose.crawling).partRotationsDeg, poseOf(NpcPose.swimming).partRotationsDeg);
      final Vector3 swims = frameOf(NpcPose.swimming).apply(Vector3.zero), crawls = frameOf(NpcPose.crawling).apply(Vector3.zero), flops = frameOf(NpcPose.bellyflop).apply(Vector3.zero);
      expectVec(crawls, swims);
      expectVec(flops, Vector3(crawls.x, crawls.y - 0.19, crawls.z));
      expect(mcPoseHeight(NpcPose.crawling), 0.6);
      final Matrix4 spins = frameOf(NpcPose.spinning);
      expect((spins.apply(const Vector3(0, 1, 0)) - spins.translation).y.abs(), closeTo(1, 1e-6));
      expect(mcPoseHeight(NpcPose.spinning), 0.6);
      final McRigPose up = mcHumanoidPose(const BodyMotion(pose: NpcPose.spinning, headPitch: 20), 0);
      expect(up.partRotationsDeg['head']!.x, closeTo(-90, 1e-9), reason: 'the server lets a spinning body look up');
    });

    test('sleeping lies flat at the lift the server gives it, whatever the yaw', () {
      for (final double yaw in <double>[0, 90, -135]) {
        final Matrix4 frame = frameOf(NpcPose.sleeping, yaw: yaw);
        expectVec(frame.apply(Vector3.zero), const Vector3(0, 0.1125, 0));
        expect(boxOf(mcPlayerRig(slim: false), McRigPose.rest, Matrix4.rotationY(-yaw) * frame).size.y, lessThan(0.6), reason: 'yaw $yaw');
      }
    });

    test('a held item raises the arm 18 degrees', () {
      final McRigPose pose = poseOf(NpcPose.standing, right: ArmHold.item);
      expect(pose.partRotationsDeg['right_arm']!.x, closeTo(-18, 1e-9));
      expect(pose.partRotationsDeg['left_arm']!.x, closeTo(0, 1e-9));
      expect(poseOf(NpcPose.sneaking, left: ArmHold.item).partRotationsDeg['left_arm']!.x, closeTo(-18 + 0.4 * 180 / math.pi, 1e-9));
    });

    test('arms at rest sway a little and never meet the body', () {
      double out(double time) => mcHumanoidPose(const BodyMotion(), time).partRotationsDeg['right_arm']!.z;
      final List<double> run = <double>[for (double time = 0; time < 200; time += 5) out(time)];
      expect(run.reduce(math.min), greaterThanOrEqualTo(-1e-9));
      expect(run.reduce(math.max) - run.reduce(math.min), greaterThan(4));
    });

    test('armor stand angles default to the client and follow the definition', () {
      final McRigPose rest = mcArmorStandPose(const NpcArmorStand());
      expect(rest.partRotationsDeg['left_arm'], const Vector3(-10, 0, -10));
      expect(rest.hidden, containsAll(<String>['left_arm', 'right_arm']));
      final McRigPose posed = mcArmorStandPose(const NpcArmorStand(
        arms: true,
        basePlate: false,
        angles: <String, List<double>>{'body': <double>[5, 10, 0], 'right_arm': <double>[-90, 0, 0]},
      ));
      expect(posed.partRotationsDeg['right_arm'], const Vector3(-90, 0, 0));
      expect(posed.partRotationsDeg['shoulder_stick'], const Vector3(5, 10, 0));
      expect(posed.hidden, <String>{'base_plate'});
    });
  });
}
