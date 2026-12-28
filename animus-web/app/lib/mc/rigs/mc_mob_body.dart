/// What a mob is drawn from: the layers of the client's models it stacks, the
/// blocks it carries, and how its settings are read.
library;

import 'package:block_stage/block_stage.dart';

import '../assets/mc_tint.dart';
import 'mc_rig.dart';
import 'mc_vanilla_layer_pose.dart';
import 'mc_vanilla_layers.dart';

/// One model layer drawn over the body.
final class McMobLayer {
  const McMobLayer(this.layer, this.texture, {this.poses = const <String>[], this.tint = mcTintNone, this.opacity = 1, this.bright = false});

  /// The generated layer key (`sheep#wool`).
  final String layer;
  final String texture;

  /// Second poses applied in order (`sitting`), each when the layer has it.
  final List<String> poses;
  final int tint;

  /// Below 1 for a see-through layer.
  final double opacity;

  /// In full light, as eyes that show in the dark.
  final bool bright;
}

/// A block model the body carries (a snow golem's pumpkin, a mooshroom's
/// mushrooms): [transform] maps block space (corner at the origin, one block
/// across) into the space of [part], or into model space with no part.
final class McMobBlock {
  const McMobBlock(this.blockKey, this.transform, {this.part});

  final String blockKey;
  final Matrix4 transform;
  final String? part;
}

final class McMobBody {
  const McMobBody({
    required this.layers,
    this.growth = 1,
    this.scale = 1,
    this.offsetPx = Vector3.zero,
    this.frame,
    this.blocks = const <McMobBlock>[],
    this.armor,
  });

  final List<McMobLayer> layers;

  /// How often the hit box of the type it is, as a slime of several sizes.
  final double growth;

  /// The renderer's own `scale()` in model space, about the model origin:
  /// a uniform scale, then a move in model pixels.
  final double scale;
  final Vector3 offsetPx;

  /// The renderer's `setupRotations` after the body turn, in the preview's
  /// rig frame (feet at the origin, facing +Z).
  final Matrix4? frame;
  final List<McMobBlock> blocks;

  /// The type whose `<type>#helmet` ... `#boots` layers carry worn armour,
  /// for humanoid mobs.
  final String? armor;
}

/// The generated layer as a rig: [scale] and [offsetPx] wrap it the way the
/// renderer's `scale()` does, about the feet.
McRig mcMobRig(String layer, {double scale = 1, Vector3 offsetPx = Vector3.zero}) {
  final McRig base = mcVanilla.rig(layer)!;
  if (scale == 1 && offsetPx == Vector3.zero) return base;
  // Model space has its origin 24 px over the feet, Y down: scaling about it
  // and moving by [offsetPx] is a part at (0, 24, 0) + scale * (offset - (0, 24, 0)).
  const Vector3 origin = Vector3(0, 24, 0);
  return base.copyWith(
    id: '${base.id}*$scale+${offsetPx.x},${offsetPx.y},${offsetPx.z}',
    parts: <McRigPart>[McRigPart(name: '_scale', pivot: origin + (offsetPx - origin) * scale, scale: scale, children: base.parts)],
  );
}

/// The pose of [layer] with its second poses [names] applied.
McRigPose mcMobPose(String layer, List<String> names) => mcLayerPose(mcVanilla.hides(layer), <McVanillaLayerPose>[
      for (final String name in names) ?mcVanilla.pose('$layer@$name'),
    ]);

/// The preview's frame for a client `setupRotations` step [clientSide],
/// which runs after the client's `180 - yaw` turn: the same step seen from
/// the preview's frame, which faces the other way.
Matrix4 mcClientFrame(Matrix4 clientSide) => Matrix4.rotationY(180) * clientSide * Matrix4.rotationY(-180);

const List<String> mcDyes = <String>[
  'white', 'orange', 'magenta', 'light_blue', 'yellow', 'lime', 'pink', 'gray', //
  'light_gray', 'cyan', 'purple', 'blue', 'brown', 'green', 'red', 'black',
];

/// `DyeColor.getTextureDiffuseColor`, in [mcDyes] order.
const List<int> mcDyeDiffuse = <int>[
  0xF9FFFE, 0xF9801D, 0xC74EBD, 0x3AB3DA, 0xFED83D, 0x80C71F, 0xF38BAA, 0x474F52, //
  0x9D9D97, 0x169C9C, 0x8932B8, 0x3C44AA, 0x835432, 0x5E7C16, 0xB02E26, 0x1D1D21,
];

/// A dye's diffuse colour as a tint; white for an unknown name.
int mcDyeTint(String dye) {
  final int index = mcDyes.indexOf(dye);
  return index < 0 ? mcTintNone : mcOpaque(mcDyeDiffuse[index]);
}

/// `ColorLerper.Type.SHEEP`: the diffuse colour at three quarters, white
/// wool a fixed light grey.
int mcWoolTint(String dye) {
  final int index = mcDyes.indexOf(dye);
  if (index <= 0) return mcOpaque(0xE6E6E6);
  final int c = mcDyeDiffuse[index];
  int part(int shift) => (((c >> shift) & 0xFF) * 0.75).floor();
  return mcOpaque(part(16) << 16 | part(8) << 8 | part(0));
}

/// The setting [key] of a body is on.
bool mcFlag(Map<String, Object?> settings, String key) => settings[key] == true;

/// The setting [key] of a body as a number from [min] to [max].
int mcNumber(Map<String, Object?> settings, String key, int fallback, int min, int max) => switch (settings[key]) {
      final int value => value.clamp(min, max),
      _ => fallback,
    };
