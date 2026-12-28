/// Where a body holds an item and where it wears one on its head: what the
/// item layers of the client do to the `PoseStack`, in model space.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../assets/mc_display_pose.dart';
import 'npc_look.dart';

const double _degrees = 180 / math.pi;

/// An item in a hand: how its model is turned, and where it is.
typedef Held = ({McDisplayPose pose, Matrix4 at});

/// Bodies that hold with `SkeletonModel.translateToHand`, a pixel further out.
const Set<String> _bony = <String>{'minecraft:skeleton', 'minecraft:stray', 'minecraft:bogged', 'minecraft:wither_skeleton', 'minecraft:parched'};

/// Bodies the client draws with `ItemInHandLayer`.
const Set<String> _handed = <String>{
  'minecraft:player', 'minecraft:mannequin', 'minecraft:armor_stand', 'minecraft:allay', 'minecraft:copper_golem', 'minecraft:vex', 'minecraft:pillager', //
  'minecraft:evoker', 'minecraft:illusioner', 'minecraft:zombie', 'minecraft:husk', 'minecraft:drowned', 'minecraft:frostbite', 'minecraft:giant', //
  'minecraft:zombie_villager', 'minecraft:piglin', 'minecraft:piglin_brute', 'minecraft:zombified_piglin', ..._bony,
};

/// What [type] holds in [slot], or null when it shows nothing there. [parts]
/// are the parts of its first layer, [raised] how far its right arm is turned
/// up in degrees.
Held? mcHeld(String type, NpcSlot slot, NpcItem item, Map<String, Matrix4> parts, Map<String, Object?> settings, {bool slim = false, bool baby = false, double raised = 0}) {
  final bool left = slot == NpcSlot.offHand;
  final double side = left ? -1 : 1;
  switch (type) {
    case 'minecraft:villager' || 'minecraft:wandering_trader':
      return left ? null : _crossed(parts['arms']);
    case 'minecraft:witch':
      return left ? null : (item.key == 'potion' ? _sniffed(parts['nose']) : _crossed(parts['arms']));
    case 'minecraft:fox':
      return left ? null : _bitten(parts['head'], sleeping: settings['sleeping'] == true, baby: baby);
    case 'minecraft:evoker' || 'minecraft:illusioner' when settings['spell'] is! String || settings['spell'] == 'none':
      return null;
  }
  // A vindicator is not among them: its arms stay crossed until it fights.
  final Matrix4? arm = !_handed.contains(type) ? null : parts[type == 'minecraft:allay' ? 'body' : (left ? 'left_arm' : 'right_arm')];
  if (arm == null) return null;
  final Matrix4 hand = switch (type) {
    'minecraft:allay' =>
      arm * Matrix4.translation(const Vector3(0, 0.0625, 0.1875)) * Matrix4.rotationX(raised) * Matrix4.scale(0.7, 0.7, 0.7) * Matrix4.translation(const Vector3(0.0625, 0, 0)),
    'minecraft:vex' => arm * Matrix4.scale(0.55, 0.55, 0.55) * Matrix4.translation(Vector3(0.046875 * side, -0.15625, 0.078125)),
    'minecraft:copper_golem' => arm * Matrix4.rotationY(-90 * side) * Matrix4.translation(const Vector3(0, 0, 0.125)),
    // `PlayerModel` and `SkeletonModel` hold a little further out.
    _ => Matrix4.translation(Vector3((slim ? 0.5 : (_bony.contains(type) ? 1 : 0)) * side / 16, 0, 0)) * arm,
  };
  // `ItemInHandLayer.submitArmWithItem`, with the offset of a baby or not.
  final Vector3 grip = baby ? const Vector3(0, 1 / 16, -4.5 / 16) : Vector3(side / 16, 2 / 16, -10 / 16);
  return (
    pose: left ? McDisplayPose.thirdPersonLeftHand : McDisplayPose.thirdPersonRightHand,
    at: hand * Matrix4.rotationX(-90) * Matrix4.rotationY(180) * Matrix4.translation(grip),
  );
}

/// `CrossedArmsItemLayer`.
Held? _crossed(Matrix4? arms) => arms == null
    ? null
    : (
        pose: McDisplayPose.ground,
        at: arms * Matrix4.rotationX(0.75 * _degrees) * Matrix4.scale(1.07, 1.07, 1.07) * Matrix4.translation(const Vector3(0, 0.13, -0.34)) * Matrix4.rotationX(180),
      );

/// `WitchItemLayer` for a potion, under the nose.
Held? _sniffed(Matrix4? nose) => nose == null
    ? null
    : (
        pose: McDisplayPose.ground,
        at: nose *
            Matrix4.translation(const Vector3(0.0625, 0.25, 0)) *
            Matrix4.rotationZ(180) *
            Matrix4.rotationX(140) *
            Matrix4.rotationZ(10) *
            Matrix4.rotationX(180),
      );

/// `FoxHeldItemLayer`, in the mouth.
Held? _bitten(Matrix4? head, {required bool sleeping, required bool baby}) {
  if (head == null) return null;
  final Vector3 mouth = switch ((baby, sleeping)) {
    (false, false) => const Vector3(0.06, 0.27, -0.5),
    (false, true) => const Vector3(0.46, 0.26, 0.22),
    (true, false) => const Vector3(0.06, 0.26, -0.5),
    (true, true) => const Vector3(0.4, 0.26, 0.15),
  };
  final Matrix4 jaw = sleeping ? Matrix4.translation(head.translation) : head;
  return (
    pose: McDisplayPose.ground,
    at: jaw * (baby ? Matrix4.scale(0.75, 0.75, 0.75) : Matrix4.identity()) * Matrix4.translation(mouth) * Matrix4.rotationX(90) * (sleeping ? Matrix4.rotationZ(90) : Matrix4.identity()),
  );
}

/// How `CustomHeadLayer` fits what is worn to the head of a body: how much it
/// shrinks for a baby, and how much higher an item and a skull sit.
typedef HeadFit = ({double scale, double item, double skull});

HeadFit mcHeadFit(String type, {bool baby = false}) {
  final bool nosed = type == 'minecraft:villager' || type == 'minecraft:zombie_villager';
  final double scale = !baby
      ? 1
      : nosed
          ? 0.85
          : (type.endsWith('piglin') ? 0.9 : 0.75);
  return (scale: scale, item: nosed ? -0.1171875 : 0, skull: nosed ? -0.07421875 : 0);
}
