/// The player, wide and slim, with every overlay layer, and the humanoid
/// armour layers that ride its parts.
///
/// Boxes and UVs are the client's `PlayerModel`: head 8x8x8 at (0,0) with
/// the hat at (32,0) inflated 0.5; body 8x12x4 at (16,16) with the jacket at
/// (16,32) inflated 0.25; right arm 4x12x4 at (40,16) (slim: 3 wide), sleeve
/// (40,32); left arm (32,48), sleeve (48,48); right leg 4x12x4 at (0,16),
/// pants (0,32); left leg (16,48), pants (0,48). Pivots: head and body at
/// (0,0,0), arms at (+-5, 2, 0), legs at (+-1.9, 12, 0). Each outer layer is a
/// part under the one it covers, so it can be hidden. Rendered at the client's
/// 0.9375 scale; feet at model y = 24. Adapted from Gloss Web.
library;

import 'package:block_stage/block_stage.dart';

import 'mc_rig.dart';

const String mcRigPlayer = 'player';

McRig mcPlayerRig({required bool slim}) {
  final double armW = slim ? 3 : 4;
  final double armX = slim ? -2 : -3;
  return McRig(
    id: slim ? 'player_slim' : mcRigPlayer,
    textureWidth: 64,
    textureHeight: 64,
    scale: 0.9375,
    heightBlocks: 1.8,
    parts: <McRigPart>[
      _covered('head', 'hat', Vector3.zero, const Vector3(-4, -8, -4), const Vector3(8, 8, 8), (0, 0), (32, 0), 0.5),
      _covered('body', 'jacket', Vector3.zero, const Vector3(-4, 0, -2), const Vector3(8, 12, 4), (16, 16), (16, 32), 0.25),
      _covered('right_arm', 'right_sleeve', const Vector3(-5, 2, 0), Vector3(armX, -2, -2), Vector3(armW, 12, 4), (40, 16), (40, 32), 0.25),
      _covered('left_arm', 'left_sleeve', const Vector3(5, 2, 0), const Vector3(-1, -2, -2), Vector3(armW, 12, 4), (32, 48), (48, 48), 0.25),
      _covered('right_leg', 'right_pants', const Vector3(-1.9, 12, 0), const Vector3(-2, 0, -2), const Vector3(4, 12, 4), (0, 16), (0, 32), 0.25),
      _covered('left_leg', 'left_pants', const Vector3(1.9, 12, 0), const Vector3(-2, 0, -2), const Vector3(4, 12, 4), (16, 48), (0, 48), 0.25),
    ],
  );
}

McRigPart _covered(String name, String layer, Vector3 pivot, Vector3 origin, Vector3 size, (double, double) skin, (double, double) outer, double inflate) => McRigPart(
      name: name,
      pivot: pivot,
      boxes: <McBox>[McBox(origin: origin, size: size, u: skin.$1, v: skin.$2)],
      children: <McRigPart>[_layer(layer, origin, size, outer, inflate)],
    );

McRigPart _layer(String name, Vector3 origin, Vector3 size, (double, double) uv, double inflate) =>
    McRigPart(name: name, pivot: Vector3.zero, boxes: <McBox>[McBox(origin: origin, size: size, u: uv.$1, v: uv.$2, inflate: inflate)]);

/// The settings of a player body that hide an outer layer, by part.
const Map<String, String> mcPlayerLayers = <String, String>{
  'hat': 'hat',
  'jacket': 'jacket',
  'leftSleeve': 'left_sleeve',
  'rightSleeve': 'right_sleeve',
  'leftPants': 'left_pants',
  'rightPants': 'right_pants',
};

/// `PlayerCapeModel`: a sheet that hangs from the shoulders, a part of the body.
const McRig mcCapeRig = McRig(
  id: 'cape',
  textureWidth: 64,
  textureHeight: 32,
  scale: 0.9375,
  heightBlocks: 0,
  parts: <McRigPart>[
    McRigPart(
      name: 'body',
      pivot: Vector3.zero,
      children: <McRigPart>[
        McRigPart(
          name: 'cape',
          pivot: Vector3(0, 0, 2),
          rotationDeg: Vector3(-6, 180, 0),
          boxes: <McBox>[McBox(origin: Vector3(-5, 0, -1), size: Vector3(10, 16, 1), u: 0, v: 0)],
        ),
      ],
    ),
  ],
);

/// The head of a player as an item: half a block wide, centred on the origin.
const McRig mcHeadRig = McRig(
  id: 'player_head',
  textureWidth: 64,
  textureHeight: 64,
  heightBlocks: 0.5,
  parts: <McRigPart>[
    McRigPart(
      name: 'head',
      pivot: Vector3(0, 28, 0),
      boxes: <McBox>[
        McBox(origin: Vector3(-4, -8, -4), size: Vector3(8, 8, 8), u: 0, v: 0),
        McBox(origin: Vector3(-4, -8, -4), size: Vector3(8, 8, 8), u: 32, v: 0, inflate: 0.5),
      ],
    ),
  ],
);

/// The armour slots that draw as a layer over a humanoid body.
enum McArmorLayer { head, chest, legs, feet }

/// `HumanoidModel.createArmorMeshSet`: helmet, chestplate and boots use the
/// outer deformation (1.0), leggings the inner (0.5); legs shrink by 0.1;
/// textures are 64x32. [headPivotY] and [legPivotY] are 0 and 12 for the
/// player, 1 and 11 for the armor stand (`ArmorStandArmorModel`), so a layer
/// rides its body's parts exactly. [scale] is the body's.
McRig mcHumanoidArmorRig(
  McArmorLayer layer, {
  double scale = 0.9375,
  double headPivotY = 0,
  double legPivotY = 12,
  double heightBlocks = 1.8,
}) {
  final double g = layer == McArmorLayer.legs ? 0.5 : 1.0;
  final List<McRigPart> parts = <McRigPart>[
    if (layer == McArmorLayer.head)
      McRigPart(
        name: 'head',
        pivot: Vector3(0, headPivotY, 0),
        boxes: <McBox>[
          McBox(origin: const Vector3(-4, -8, -4), size: const Vector3(8, 8, 8), u: 0, v: 0, inflate: g),
          McBox(origin: const Vector3(-4, -8, -4), size: const Vector3(8, 8, 8), u: 32, v: 0, inflate: g + 0.5),
        ],
      ),
    if (layer == McArmorLayer.chest || layer == McArmorLayer.legs)
      McRigPart(
        name: 'body',
        pivot: Vector3.zero,
        boxes: <McBox>[McBox(origin: const Vector3(-4, 0, -2), size: const Vector3(8, 12, 4), u: 16, v: 16, inflate: g)],
      ),
    if (layer == McArmorLayer.chest) ...<McRigPart>[
      McRigPart(
        name: 'right_arm',
        pivot: const Vector3(-5, 2, 0),
        boxes: <McBox>[McBox(origin: const Vector3(-3, -2, -2), size: const Vector3(4, 12, 4), u: 40, v: 16, inflate: g)],
      ),
      McRigPart(
        name: 'left_arm',
        pivot: const Vector3(5, 2, 0),
        boxes: <McBox>[McBox(origin: const Vector3(-1, -2, -2), size: const Vector3(4, 12, 4), u: 40, v: 16, inflate: g, mirror: true)],
      ),
    ],
    if (layer == McArmorLayer.legs || layer == McArmorLayer.feet) ...<McRigPart>[
      McRigPart(
        name: 'right_leg',
        pivot: Vector3(-1.9, legPivotY, 0),
        boxes: <McBox>[McBox(origin: const Vector3(-2, 0, -2), size: const Vector3(4, 12, 4), u: 0, v: 16, inflate: g - 0.1)],
      ),
      McRigPart(
        name: 'left_leg',
        pivot: Vector3(1.9, legPivotY, 0),
        boxes: <McBox>[McBox(origin: const Vector3(-2, 0, -2), size: const Vector3(4, 12, 4), u: 0, v: 16, inflate: g - 0.1, mirror: true)],
      ),
    ],
  ];
  return McRig(
    id: 'armor_${layer.name}',
    textureWidth: 64,
    textureHeight: 32,
    scale: scale,
    heightBlocks: heightBlocks,
    parts: parts,
  );
}
