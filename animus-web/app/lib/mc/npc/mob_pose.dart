/// The parts of a mob at one moment: its idle, the head that looks, the legs
/// that walk and the arms that sway. Every layer of a mob has the same part names, so
/// one call does each of them.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart' show wrapDegrees;
import '../rigs/mc_armor_stand_rig.dart' show mcRadians;
import '../rigs/mc_rig.dart';
import 'mob_idle.dart';
import 'npc_look.dart' show NpcPose;

const double _degrees = 180 / math.pi;

/// Bodies whose head is a part of the trunk, or that never turn it.
const Set<String> _stiff = <String>{
  'minecraft:axolotl', 'minecraft:cod', 'minecraft:salmon', 'minecraft:tropical_fish', 'minecraft:pufferfish', 'minecraft:ender_dragon', 'minecraft:bee', //
  'minecraft:phantom', 'minecraft:turtle', 'minecraft:frog', 'minecraft:dolphin',
};

/// Legs that swing half as far as the usual 1.4 radians.
const Set<String> _shortSteps = <String>{
  'minecraft:villager', 'minecraft:wandering_trader', 'minecraft:witch', 'minecraft:evoker', 'minecraft:illusioner', 'minecraft:pillager', 'minecraft:vindicator', //
};

/// Bodies with arms and legs that a seat bends (`HumanoidModel` and
/// `IllagerModel`).
const Set<String> _sits = <String>{
  'minecraft:zombie', 'minecraft:husk', 'minecraft:drowned', 'minecraft:zombie_villager', 'minecraft:giant', //
  'minecraft:skeleton', 'minecraft:stray', 'minecraft:bogged', 'minecraft:wither_skeleton', 'minecraft:parched', //
  'minecraft:piglin', 'minecraft:piglin_brute', 'minecraft:zombified_piglin', //
  'minecraft:evoker', 'minecraft:illusioner', 'minecraft:pillager', 'minecraft:vindicator', //
};

/// `Mth.triangleWave`.
double _triangle(double index, double period) => ((index % period - period * 0.5).abs() - period * 0.25) / (period * 0.25);

/// [rest] of a layer of [type] with [motion] in it, [time] in ticks. A part
/// that [rest] turns, such as the legs of a sitting cat, keeps its place.
/// [holds] is true with something in the hand.
McRigPose mcMobMotion(String type, McRig rig, McRigPose rest, BodyMotion motion, double time, {Map<String, Object?> settings = const <String, Object?>{}, bool holds = false}) {
  final Map<String, McRigPart> parts = _partsOf(rig);
  final MobIdle idle = mcMobIdle(type, settings, time, holds: holds);
  bool free(String name) => parts.containsKey(name) && !rest.partRotationsDeg.containsKey(name) && !rest.partOffsetsPx.containsKey(name);
  final Map<String, Vector3> turns = <String, Vector3>{
    ...rest.partRotationsDeg,
    for (final MapEntry<String, Vector3> each in idle.turns.entries)
      if (free(each.key)) each.key: each.value,
  };
  final Map<String, Vector3> moves = <String, Vector3>{
    ...rest.partOffsetsPx,
    for (final MapEntry<String, Vector3> each in idle.moves.entries)
      if (free(each.key)) each.key: each.value,
  };
  final double phase = motion.walkPhase, speed = motion.walkSpeed;
  final double yaw = wrapDegrees(motion.headYaw - motion.bodyYaw);

  void turn(String name, Vector3 by) {
    if (!parts.containsKey(name) || rest.partRotationsDeg.containsKey(name)) return;
    turns[name] = (turns[name] ?? parts[name]!.rotationDeg) + by;
  }

  if (!_stiff.contains(type)) {
    if (parts.containsKey('head_parts')) {
      // `AbstractEquineModel`: it nods as it goes.
      final double nod = speed > 0.2 ? math.cos(phase * 0.8) * 0.15 * speed * _degrees : 0;
      turn('head_parts', Vector3(motion.headPitch + nod, yaw.clamp(-20, 20), 0));
    } else {
      turn(parts.containsKey('center_head') ? 'center_head' : 'head', Vector3(motion.headPitch, yaw, 0));
    }
  }

  if (type == 'minecraft:warden') {
    // `WardenModel.animateIdlePose`; its cosine at tick 0 is in the resting pose.
    final double across = math.sin(time * 0.1) * _degrees, along = (math.cos(time * 0.1) - 1) * _degrees;
    turn('head', Vector3(across * 0.06, 0, along * 0.06));
    turn('body', Vector3(along * 0.025, 0, across * 0.025));
  }

  if (parts.containsKey('left_middle_hind_leg')) {
    _spider(turn, phase * 0.6662, speed);
  } else if (type == 'minecraft:iron_golem') {
    final double wave = _triangle(phase, 13);
    turn('right_leg', Vector3(-1.5 * wave * speed * _degrees, 0, 0));
    turn('left_leg', Vector3(1.5 * wave * speed * _degrees, 0, 0));
    turn('right_arm', Vector3((-0.2 + 1.5 * wave) * speed * _degrees, 0, 0));
    turn('left_arm', Vector3((-0.2 - 1.5 * wave) * speed * _degrees, 0, 0));
    return rest.copyWith(partRotationsDeg: turns, partOffsetsPx: moves);
  } else if (type == 'minecraft:turtle') {
    // `TurtleModel` on land: the flippers row.
    final double row = math.cos(phase * 5) * speed * _degrees;
    turn('right_front_leg', Vector3(0, -row * 8, 0));
    turn('left_front_leg', Vector3(0, row * 8, 0));
    turn('right_hind_leg', Vector3(0, -row * 3, 0));
    turn('left_hind_leg', Vector3(0, row * 3, 0));
  } else {
    final double step = math.cos(phase * 0.6662) * speed * _degrees;
    if (parts.containsKey('head_parts')) {
      turn('right_hind_leg', Vector3(-step * 0.5, 0, 0));
      turn('left_hind_leg', Vector3(step * 0.5, 0, 0));
      turn('left_front_leg', Vector3(-step * 0.8, 0, 0));
      turn('right_front_leg', Vector3(step * 0.8, 0, 0));
    } else {
      final double swing = step * (_shortSteps.contains(type) ? 0.7 : 1.4);
      for (final String forward in const <String>['right_leg', 'right_hind_leg', 'left_front_leg', 'left_mid_leg']) {
        turn(forward, Vector3(swing, 0, 0));
      }
      for (final String back in const <String>['left_leg', 'left_hind_leg', 'right_front_leg', 'right_mid_leg']) {
        turn(back, Vector3(-swing, 0, 0));
      }
    }
  }

  if (motion.pose == NpcPose.sitting && _sits.contains(type)) {
    for (final (String side, double way) in const <(String, double)>[('right', 1), ('left', -1)]) {
      turns['${side}_leg'] = mcRadians(-1.4137167, way * math.pi / 10, way * 0.07853982);
      // Arms that are held out stay so.
      if ((parts['${side}_arm']?.rotationDeg.x ?? 90).abs() <= 40) turn('${side}_arm', const Vector3(-36, 0, 0));
    }
  }

  if (parts.containsKey('right_leg')) {
    for (final (String name, double side) in const <(String, double)>[('right_arm', 1), ('left_arm', -1)]) {
      final McRigPart? arm = parts[name];
      // Arms that hang swing against the legs, raised ones only sway. The
      // sway at tick 0 is in the resting pose already.
      if (arm == null) continue;
      final double walk = arm.rotationDeg.x.abs() > 40 ? 0 : -side * math.cos(phase * 0.6662) * speed;
      turn(name, Vector3((walk + side * math.sin(time * 0.067) * 0.05) * _degrees, 0, side * (math.cos(time * 0.09) - 1) * 0.05 * _degrees));
    }
  }
  final ArmSwing? blow = motion.swing;
  if (blow != null && blow.share > 0) {
    final double rest = 1 - blow.share, eased = 1 - rest * rest * rest * rest;
    final double lift = math.sin(blow.share * math.pi);
    turn(blow.hand == SwingHand.main ? 'right_arm' : 'left_arm', Vector3(-(math.sin(eased * math.pi) * 1.2 + lift * 0.525) * _degrees, 0, 0));
  }
  return rest.copyWith(partRotationsDeg: turns, partOffsetsPx: moves);
}

/// `SpiderModel`: every pair a quarter of a step after the one before it.
void _spider(void Function(String name, Vector3 by) turn, double at, double speed) {
  const List<(String, double)> pairs = <(String, double)>[('hind_leg', 0), ('middle_hind_leg', math.pi), ('middle_front_leg', math.pi / 2), ('front_leg', math.pi * 3 / 2)];
  for (final (String pair, double shift) in pairs) {
    final double across = -math.cos(at * 2 + shift) * 0.4 * speed * _degrees, up = (math.sin(at + shift) * 0.4).abs() * speed * _degrees;
    turn('right_$pair', Vector3(0, across, up));
    turn('left_$pair', Vector3(0, -across, -up));
  }
}

final Expando<Map<String, McRigPart>> _named = Expando<Map<String, McRigPart>>('parts by name');

Map<String, McRigPart> _partsOf(McRig rig) => _named[rig] ??= <String, McRigPart>{for (final McRigPart part in rig.allParts) part.name: part};
