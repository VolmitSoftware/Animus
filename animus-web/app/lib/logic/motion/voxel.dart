/// Blocks as movement sees them, after `VoxelSnapshot.Cell` and
/// `CollisionCells` on the server.
library;

import 'dart:math' as math;

/// A collision box inside a block; it may rise to 1.5.
typedef VoxelBox = ({double minX, double minY, double minZ, double maxX, double maxY, double maxZ});

enum VoxelFluid { none, water, lava }

/// How a block is opened by hand.
enum VoxelOpening { door, gate, trapdoor }

const VoxelBox _full = (minX: 0, minY: 0, minZ: 0, maxX: 1, maxY: 1, maxZ: 1);

const Set<String> _hazards = <String>{
  'lava', 'fire', 'soul_fire', 'magma_block', 'campfire', 'soul_campfire', 'cactus', 'sweet_berry_bush', 'wither_rose', 'powder_snow', 'pointed_dripstone', //
};
const Set<String> _climbable = <String>{
  'ladder', 'vine', 'scaffolding', 'twisting_vines', 'twisting_vines_plant', 'weeping_vines', 'weeping_vines_plant', 'cave_vines', 'cave_vines_plant', //
};

final class Voxel {
  const Voxel(this.boxes, {this.fluid = VoxelFluid.none, this.hazard = false, this.climbable = false, this.opened});

  static const Voxel air = Voxel(<VoxelBox>[]);
  static const Voxel solid = Voxel(<VoxelBox>[_full]);

  /// The block with the id [block], without its namespace, and the collision
  /// [boxes] of its state. [openBoxes] are those once opened by hand.
  factory Voxel.of(String block, List<VoxelBox> boxes, {bool waterlogged = false, List<VoxelBox>? openBoxes}) => Voxel(
    block == 'scaffolding' ? const <VoxelBox>[(minX: 0, minY: .875, minZ: 0, maxX: 1, maxY: 1, maxZ: 1)] : _few(boxes),
    fluid: block == 'lava'
        ? VoxelFluid.lava
        : waterlogged || block == 'water' || block == 'bubble_column'
        ? VoxelFluid.water
        : VoxelFluid.none,
    hazard: _hazards.contains(block),
    climbable: _climbable.contains(block),
    opened: openBoxes == null ? null : Voxel.of(block, openBoxes, waterlogged: waterlogged),
  );

  static List<VoxelBox> _few(List<VoxelBox> boxes) => boxes.length <= 16
      ? boxes
      : <VoxelBox>[
          boxes.reduce(
            (VoxelBox a, VoxelBox b) => (
              minX: math.min(a.minX, b.minX),
              minY: math.min(a.minY, b.minY),
              minZ: math.min(a.minZ, b.minZ),
              maxX: math.max(a.maxX, b.maxX),
              maxY: math.max(a.maxY, b.maxY),
              maxZ: math.max(a.maxZ, b.maxZ),
            ),
          ),
        ];

  /// How the block with the id [block] is opened; null for one that is not.
  static VoxelOpening? opening(String block) => block.startsWith('iron_')
      ? null
      : block.endsWith('_trapdoor')
      ? VoxelOpening.trapdoor
      : block.endsWith('_door')
      ? VoxelOpening.door
      : block.endsWith('_fence_gate')
      ? VoxelOpening.gate
      : null;

  /// The boxes of an open door, gate or trapdoor facing [facing].
  static List<VoxelBox> openShape(VoxelOpening kind, String facing, {bool rightHinge = false}) {
    const double panel = 0.1875;
    final String side = switch ((kind, facing)) {
      (VoxelOpening.gate, _) => '',
      (VoxelOpening.trapdoor, _) => facing,
      (_, 'south') => rightHinge ? 'east' : 'west',
      (_, 'west') => rightHinge ? 'south' : 'north',
      (_, 'north') => rightHinge ? 'west' : 'east',
      _ => rightHinge ? 'north' : 'south',
    };
    return switch (side) {
      'north' => const <VoxelBox>[(minX: 0, minY: 0, minZ: 1 - panel, maxX: 1, maxY: 1, maxZ: 1)],
      'south' => const <VoxelBox>[(minX: 0, minY: 0, minZ: 0, maxX: 1, maxY: 1, maxZ: panel)],
      'west' => const <VoxelBox>[(minX: 1 - panel, minY: 0, minZ: 0, maxX: 1, maxY: 1, maxZ: 1)],
      'east' => const <VoxelBox>[(minX: 0, minY: 0, minZ: 0, maxX: panel, maxY: 1, maxZ: 1)],
      _ => const <VoxelBox>[],
    };
  }

  final List<VoxelBox> boxes;
  final VoxelFluid fluid;
  final bool hazard, climbable;

  /// The block once opened by hand; null for one that is not opened.
  final Voxel? opened;

  bool get water => fluid == VoxelFluid.water;
  Voxel get whenOpen => opened ?? this;
}

/// Reads the block at a place; null where the world is not known.
typedef VoxelReader = Voxel? Function(int x, int y, int z);

/// All blocks that are known of a world.
abstract interface class VoxelWorld {
  Voxel? at(int x, int y, int z);

  /// Whether every chunk from one to the other is there.
  bool loaded(int fromX, int fromZ, int toX, int toZ);
}

/// The blocks a way is looked for in.
abstract interface class VoxelField {
  Voxel? at(int x, int y, int z);

  /// Whether a place lies within the blocks read, known or not.
  bool contains(int x, int y, int z);

  /// Whether every chunk within them was loaded.
  bool get complete;
}
