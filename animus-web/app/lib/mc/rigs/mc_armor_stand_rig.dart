/// The armor stand, whose parts stand in the angles of its settings: boxes,
/// UVs and pivots of `ArmorStandModel`. Model space, Y down, feet at y = 24.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import 'mc_rig.dart';

const double _degPerRad = 180 / math.pi;

/// `PartPose` radians as the rig's degrees.
Vector3 mcRadians(double x, double y, double z) => Vector3(x * _degPerRad, y * _degPerRad, z * _degPerRad);

/// `ArmorStand`'s default part angles, degrees (`DEFAULT_*_POSE`).
const Map<String, Vector3> mcArmorStandDefaultAngles = <String, Vector3>{
  'head': Vector3.zero,
  'body': Vector3.zero,
  'left_arm': Vector3(-10, 0, -10),
  'right_arm': Vector3(-15, 0, 10),
  'left_leg': Vector3(-1, 0, -1),
  'right_leg': Vector3(1, 0, 1),
};

McRig mcArmorStandRig() => const McRig(
  id: 'armor_stand',
  textureWidth: 64,
  textureHeight: 64,
  heightBlocks: 1.975,
  parts: <McRigPart>[
    McRigPart(name: 'head', pivot: Vector3(0, 1, 0), boxes: <McBox>[McBox(origin: Vector3(-1, -7, -1), size: Vector3(2, 7, 2), u: 0, v: 0)]),
    McRigPart(name: 'body', pivot: Vector3.zero, boxes: <McBox>[McBox(origin: Vector3(-6, 0, -1.5), size: Vector3(12, 3, 3), u: 0, v: 26)]),
    McRigPart(name: 'right_arm', pivot: Vector3(-5, 2, 0), boxes: <McBox>[McBox(origin: Vector3(-2, -2, -1), size: Vector3(2, 12, 2), u: 24, v: 0)]),
    McRigPart(
      name: 'left_arm',
      pivot: Vector3(5, 2, 0),
      boxes: <McBox>[McBox(origin: Vector3(0, -2, -1), size: Vector3(2, 12, 2), u: 32, v: 16, mirror: true)],
    ),
    McRigPart(name: 'right_leg', pivot: Vector3(-1.9, 12, 0), boxes: <McBox>[McBox(origin: Vector3(-1, 0, -1), size: Vector3(2, 11, 2), u: 8, v: 0)]),
    McRigPart(
      name: 'left_leg',
      pivot: Vector3(1.9, 12, 0),
      boxes: <McBox>[McBox(origin: Vector3(-1, 0, -1), size: Vector3(2, 11, 2), u: 40, v: 16, mirror: true)],
    ),
    McRigPart(name: 'right_body_stick', pivot: Vector3.zero, boxes: <McBox>[McBox(origin: Vector3(-3, 3, -1), size: Vector3(2, 7, 2), u: 16, v: 0)]),
    McRigPart(name: 'left_body_stick', pivot: Vector3.zero, boxes: <McBox>[McBox(origin: Vector3(1, 3, -1), size: Vector3(2, 7, 2), u: 48, v: 16)]),
    McRigPart(name: 'shoulder_stick', pivot: Vector3.zero, boxes: <McBox>[McBox(origin: Vector3(-4, 10, -1), size: Vector3(8, 2, 2), u: 0, v: 48)]),
    McRigPart(name: 'base_plate', pivot: Vector3(0, 12, 0), boxes: <McBox>[McBox(origin: Vector3(-6, 11, -6), size: Vector3(12, 1, 12), u: 0, v: 32)]),
  ],
);

/// `HumanoidModel.BABY_TRANSFORMER` as the small armor stand uses it: the
/// head moves down 16 px and scales by 0.75, every other root part moves down
/// 24 px and halves, so the feet stay on the ground.
McRig mcSmallTransform(McRig rig, {Set<String> headParts = const <String>{'head'}}) {
  McRigPart scaled(McRigPart part) {
    final bool head = headParts.contains(part.name);
    final double scale = head ? 0.75 : 0.5;
    final double drop = head ? 16 : 24;
    return McRigPart(
      name: part.name,
      pivot: Vector3(part.pivot.x * scale, (part.pivot.y + drop) * scale, part.pivot.z * scale),
      rotationDeg: part.rotationDeg,
      scale: part.scale * scale,
      boxes: part.boxes,
      children: part.children,
    );
  }

  return rig.copyWith(id: '${rig.id}_small', parts: <McRigPart>[for (final McRigPart part in rig.parts) scaled(part)], heightBlocks: rig.heightBlocks / 2);
}
