/// The parts of a body at one moment, as `HumanoidModel.setupAnim` turns them,
/// and the turn of the whole body from `LivingEntityRenderer.setupRotations`.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/resting.dart';
import '../rigs/mc_armor_stand_rig.dart';
import '../rigs/mc_mob_body.dart' show mcClientFrame;
import '../rigs/mc_rig.dart';
import 'npc_look.dart';

/// `HumanoidModel.ArmPose`.
enum ArmHold { empty, item, block, bow, trident, crossbowCharge, crossbowHold, spyglass, horn, brush, spear }

/// How an arm that holds [item] is held, raised for use or not
/// (`AvatarRenderer.getArmPose`).
ArmHold armHoldOf(NpcItem? item, {bool used = false}) {
  if (item == null) return ArmHold.empty;
  if (item.key == 'crossbow' && item.component('charged_projectiles')?.contains('{') == true) return ArmHold.crossbowHold;
  if (used) {
    switch (item.key) {
      case 'shield':
        return ArmHold.block;
      case 'bow':
        return ArmHold.bow;
      case 'trident':
        return ArmHold.trident;
      case 'crossbow':
        return ArmHold.crossbowCharge;
      case 'spyglass':
        return ArmHold.spyglass;
      case 'goat_horn':
        return ArmHold.horn;
      case 'brush':
        return ArmHold.brush;
    }
    if (item.component('blocks_attacks') != null) return ArmHold.block;
  }
  return item.key.endsWith('_spear') ? ArmHold.spear : ArmHold.item;
}

/// The client's `Avatar.DEFAULT_VEHICLE_ATTACHMENT`: a seated player's feet
/// sit this far below its seat.
const double mcPlayerVehicleAttachment = 0.6;

/// How high the hit box of a player in [pose] is.
double mcPoseHeight(NpcPose pose) => switch (pose) {
      NpcPose.standing || NpcPose.sitting => 1.8,
      NpcPose.sneaking => 1.5,
      NpcPose.swimming || NpcPose.crawling || NpcPose.bellyflop || NpcPose.spinning => 0.6,
      NpcPose.sleeping => 0.2,
    };

/// Where the server puts and turns a body in its pose, from its feet on.
Stance _rests(BodyMotion motion) => restingStance(motion.pose, (at: Place.zero, yaw: motion.bodyYaw, head: motion.headYaw, pitch: motion.headPitch), scale: 1);

/// One part in radians, and how far it is from where it rests, in pixels.
final class _Limb {
  double x = 0, y = 0, z = 0, dx = 0, dy = 0, dz = 0;

  void sway(double time, double side) {
    z += side * (math.cos(time * 0.09) * 0.05 + 0.05);
    x += side * math.sin(time * 0.067) * 0.05;
  }
}

/// Ticks a crossbow takes to load.
const double _crossbowTicks = 25;

/// A player's parts at [time] ticks. The body yaw is not in it.
McRigPose mcHumanoidPose(BodyMotion motion, double time, {ArmHold right = ArmHold.empty, ArmHold left = ArmHold.empty}) {
  final _Limb head = _Limb(), body = _Limb(), rightArm = _Limb(), leftArm = _Limb(), rightLeg = _Limb(), leftLeg = _Limb();
  final double phase = motion.walkPhase, speed = motion.walkSpeed;
  final bool gliding = motion.gait == Gait.gliding, sits = motion.pose == NpcPose.sitting;
  final bool swims = !gliding && (motion.pose == NpcPose.swimming || motion.pose == NpcPose.crawling || motion.pose == NpcPose.bellyflop);

  head
    ..x = gliding ? -math.pi / 4 : _rests(motion).pitch * math.pi / 180
    ..y = wrapDegrees(motion.headYaw - motion.bodyYaw) * math.pi / 180;
  rightArm.x = math.cos(phase * 0.6662 + math.pi) * speed;
  leftArm.x = math.cos(phase * 0.6662) * speed;
  rightLeg
    ..x = math.cos(phase * 0.6662) * 1.4 * speed
    ..y = 0.005
    ..z = 0.005;
  leftLeg
    ..x = math.cos(phase * 0.6662 + math.pi) * 1.4 * speed
    ..y = -0.005
    ..z = -0.005;
  if (sits) {
    rightArm.x -= math.pi / 5;
    leftArm.x -= math.pi / 5;
    rightLeg
      ..x = -1.4137167
      ..y = math.pi / 10
      ..z = 0.07853982;
    leftLeg
      ..x = -1.4137167
      ..y = -math.pi / 10
      ..z = -0.07853982;
  }

  final ItemUse? using = motion.using;
  bool both(ArmHold how) => how == ArmHold.bow || how == ArmHold.crossbowCharge || how == ArmHold.crossbowHold;
  bool leads(ArmHold how) => both(how) || how == ArmHold.trident;
  void hold({required bool main}) => _hold(main ? right : left, main ? rightArm : leftArm, main ? leftArm : rightArm, head, side: main ? 1 : -1, sneaks: motion.pose == NpcPose.sneaking, ticks: using?.ticks ?? 0);
  // Where both hands hold something, the arm that is posed later wins.
  final bool rightFirst = using == null ? both(left) : using.hand == SwingHand.main;
  hold(main: rightFirst);
  if (!leads(rightFirst ? right : left)) hold(main: !rightFirst);

  final ArmSwing? swing = motion.swing;
  if (swing != null && swing.share > 0) _swing(swing, head, body, rightArm, leftArm);
  if (motion.pose == NpcPose.sneaking) {
    body
      ..x = 0.5
      ..dy += 3.2;
    rightArm
      ..x += 0.4
      ..dy += 3.2;
    leftArm
      ..x += 0.4
      ..dy += 3.2;
    rightLeg.dz += 4;
    leftLeg.dz += 4;
    head.dy += 4.2;
  }
  if (right != ArmHold.spyglass || using == null) rightArm.sway(time, 1);
  if (left != ArmHold.spyglass || using == null) leftArm.sway(time, -1);
  if (swims) _swim(phase, head, rightArm, leftArm, rightLeg, leftLeg, swing: swing, using: using != null);

  final Map<String, _Limb> limbs = <String, _Limb>{'head': head, 'body': body, 'right_arm': rightArm, 'left_arm': leftArm, 'right_leg': rightLeg, 'left_leg': leftLeg};
  return McRigPose(
    partRotationsDeg: <String, Vector3>{for (final MapEntry<String, _Limb> each in limbs.entries) each.key: mcRadians(each.value.x, each.value.y, each.value.z)},
    partOffsetsPx: <String, Vector3>{
      for (final MapEntry<String, _Limb> each in limbs.entries)
        if (each.value case _Limb(:final double dx, :final double dy, :final double dz) when dx != 0 || dy != 0 || dz != 0) each.key: Vector3(dx, dy, dz),
    },
  );
}

/// [arm] holds something, [other] helps where it takes both. [side] is 1 for
/// the right arm.
void _hold(ArmHold how, _Limb arm, _Limb other, _Limb head, {required double side, required bool sneaks, required double ticks}) {
  switch (how) {
    case ArmHold.empty:
      arm.y = 0;
    case ArmHold.item:
      arm
        ..x = arm.x * 0.5 - math.pi / 10
        ..y = 0;
    case ArmHold.block:
      arm
        ..x = arm.x * 0.5 - 0.9424779 + head.x.clamp(-math.pi * 4 / 9, 0.43633232)
        ..y = -side * math.pi / 6 + head.y.clamp(-math.pi / 6, math.pi / 6);
    case ArmHold.bow:
      arm
        ..x = -math.pi / 2 + head.x
        ..y = -0.1 * side + head.y;
      other
        ..x = -math.pi / 2 + head.x
        ..y = 0.5 * side + head.y;
    case ArmHold.trident:
      arm
        ..x = arm.x * 0.5 - math.pi
        ..y = 0;
    case ArmHold.crossbowCharge:
      final double drawn = (ticks / _crossbowTicks).clamp(0, 1).toDouble();
      arm
        ..x = -0.97079635
        ..y = -0.8 * side;
      other
        ..x = -0.97079635 + (-math.pi / 2 + 0.97079635) * drawn
        ..y = (0.4 + 0.45 * drawn) * side;
    case ArmHold.crossbowHold:
      arm
        ..x = -math.pi / 2 + head.x + 0.1
        ..y = -0.3 * side + head.y;
      other
        ..x = -1.5 + head.x
        ..y = 0.6 * side + head.y;
    case ArmHold.spyglass:
      arm
        ..x = (head.x - 1.9198622 - (sneaks ? math.pi / 12 : 0)).clamp(-2.4, 3.3)
        ..y = head.y - side * math.pi / 12;
    case ArmHold.horn:
      arm
        ..x = head.x.clamp(-1.2, 1.2) - 1.4835298
        ..y = head.y - side * math.pi / 6;
    case ArmHold.brush:
      arm
        ..x = arm.x * 0.5 - math.pi / 5
        ..y = 0;
    case ArmHold.spear:
      arm
        ..x = (-math.pi / 2 + head.x + 0.8).clamp(-math.pi * 2 / 3, math.pi / 6)
        ..y = (-0.1 * side + head.y).clamp(-math.pi / 3, math.pi / 3);
  }
}

/// `setupAttackAnimation` of a blow.
void _swing(ArmSwing swing, _Limb head, _Limb body, _Limb rightArm, _Limb leftArm) {
  final double share = swing.share;
  final bool main = swing.hand == SwingHand.main;
  body.y = math.sin(math.sqrt(share) * math.pi * 2) * 0.2 * (main ? 1 : -1);
  final double out = math.sin(body.y) * 5, across = math.cos(body.y) * 5;
  rightArm
    ..dz = out
    ..dx = 5 - across
    ..y += body.y;
  leftArm
    ..dz = -out
    ..dx = across - 5
    ..y += body.y
    ..x += body.y;
  final double rest = 1 - share, eased = 1 - rest * rest * rest * rest;
  final double lift = math.sin(share * math.pi);
  (main ? rightArm : leftArm)
    ..x -= math.sin(eased * math.pi) * 1.2 + lift * -(head.x - 0.7) * 0.75
    ..y += body.y * 2
    ..z -= lift * 0.4;
}

/// `setupSwimAnimation` at its full strength.
void _swim(double phase, _Limb head, _Limb rightArm, _Limb leftArm, _Limb rightLeg, _Limb leftLeg, {required ArmSwing? swing, required bool using}) {
  head.x = -math.pi / 4;
  final double at = phase % 26;
  double reach(double x) => -65 * x + x * x;
  final (double x, double z) = at < 14
      ? (0, 1.8707964 * reach(at) / reach(14))
      : at < 22
          ? (math.pi / 2 * (at - 14) / 8, 1.8707964 * (1 - (at - 14) / 8))
          : (math.pi / 2 * (1 - (at - 22) / 4), 0);
  if (!using) {
    if (swing?.hand != SwingHand.main) {
      rightArm
        ..x = x
        ..y = math.pi
        ..z = math.pi - z;
    }
    if (swing?.hand != SwingHand.off) {
      leftArm
        ..x = x
        ..y = math.pi
        ..z = math.pi + z;
    }
  }
  rightLeg.x = 0.3 * math.cos(phase / 3);
  leftLeg.x = 0.3 * math.cos(phase / 3 + math.pi);
}

/// The client's extra turns and moves of a whole body in its own frame, feet
/// at the origin and facing +Z: `Ry(-yaw) * frame * rig`.
Matrix4 mcBodyFrame(BodyMotion motion, double time) {
  final Matrix4? fallen = mcDeathFrame(motion.death);
  final Stance rests = _rests(motion);
  final Matrix4 lifted = Matrix4.translation(Vector3(rests.at.x, rests.at.y, rests.at.z));
  if (motion.gait == Gait.gliding) return _over(fallen, mcClientFrame(Matrix4.rotationX(-90 - motion.headPitch)));
  return _over(
    fallen,
    switch (motion.pose) {
      NpcPose.standing => Matrix4.identity(),
      // `AvatarRenderer.getRenderOffset`: crouching drops 2/16.
      NpcPose.sneaking => Matrix4.translation(const Vector3(0, -2 / 16, 0)),
      NpcPose.swimming || NpcPose.crawling => _swimFrame,
      NpcPose.bellyflop => lifted * _swimFrame,
      NpcPose.spinning => mcClientFrame(Matrix4.rotationX(-90 - rests.pitch)) * Matrix4.rotationY(time * -75 % 360),
      // Without a bed the client ignores the usual turn.
      NpcPose.sleeping => lifted *
          Matrix4.rotationY(2 * motion.bodyYaw) *
          Matrix4.rotationZ(90) *
          Matrix4.rotationY(90),
      NpcPose.sitting => Matrix4.translation(const Vector3(0, -mcPlayerVehicleAttachment, 0)),
    },
  );
}

Matrix4 _over(Matrix4? outer, Matrix4 inner) => outer == null ? inner : outer * inner;

final Matrix4 _swimFrame = mcClientFrame(Matrix4.rotationX(-90) * Matrix4.translation(const Vector3(0, -1, 0.3)));

/// A body that died [ticks] ago falls on its side; null while it lives.
Matrix4? mcDeathFrame(double ticks, {double flip = 90}) =>
    ticks <= 0 ? null : mcClientFrame(Matrix4.rotationZ(math.sqrt(math.max(0, (ticks - 1) / 20 * 1.6)).clamp(0, 1) * flip));

/// Armor stand part angles: the definition's, else the client's defaults;
/// the body sticks follow the body; arms and base plate per flag.
McRigPose mcArmorStandPose(NpcArmorStand look) {
  final Map<String, Vector3> angles = <String, Vector3>{
    for (final MapEntry<String, Vector3> entry in mcArmorStandDefaultAngles.entries)
      entry.key: look.angles[entry.key] == null
          ? entry.value
          : Vector3(look.angles[entry.key]![0], look.angles[entry.key]![1], look.angles[entry.key]![2]),
  };
  final Vector3 body = angles['body']!;
  angles['right_body_stick'] = body;
  angles['left_body_stick'] = body;
  angles['shoulder_stick'] = body;
  return McRigPose(
    partRotationsDeg: angles,
    hidden: <String>{
      if (!look.arms) ...<String>{'left_arm', 'right_arm'},
      if (!look.basePlate) 'base_plate',
    },
  );
}
