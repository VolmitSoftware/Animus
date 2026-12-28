import 'package:block_stage/block_stage.dart';

import '../../logic/motion/voxel.dart';
import '../../logic/terrain/terrain_data.dart';
import '../../logic/terrain/terrain_volume.dart';
import 'terrain_models.dart';

List<VoxelBox> _boxesOf(StageBlock block) => <VoxelBox>[
  for (final Bounds3 each in block.solid) (minX: each.min.x, minY: each.min.y, minZ: each.min.z, maxX: each.max.x, maxY: each.max.y, maxZ: each.max.z),
];

/// The blocks of [land] for what rests on them, in the places of the stage.
VoxelReader voxelsOf(Ground land) =>
    (int x, int y, int z) => !land.grid.box.contains(x, y, z)
    ? null
    : switch (land.grid.blockAt(x, y, z)) {
        null => Voxel.air,
        final StageBlock block => Voxel(_boxesOf(block)),
      };

/// The blocks a server sent for what walks through them, in the places of the
/// world, after `BlockCells`.
final class TerrainVoxels implements VoxelWorld {
  TerrainVoxels(this.volume, this.models);

  final TerrainVolume volume;
  final TerrainModels models;
  final Map<int, Voxel> _read = <int, Voxel>{};

  @override
  Voxel? at(int x, int y, int z) => switch (volume.indexAt(x, y, z)) {
    terrainUnknownCell => null,
    final int index => _read[index] ??= _voxelOf(volume.palette[index]),
  };

  @override
  bool loaded(int fromX, int fromZ, int toX, int toZ) {
    for (int x = fromX; x <= toX; x++) {
      for (int z = fromZ; z <= toZ; z++) {
        if (volume.column(x, z) == null) return false;
      }
    }
    return true;
  }

  Voxel _voxelOf(String text) {
    final TerrainBlockState state = TerrainBlockState.parse(text);
    return Voxel.of(state.key, _boxesOf(models.of(text)), waterlogged: state.waterlogged, openBoxes: _opened(state));
  }

  /// A lower trapdoor is a floor or a step, so nobody opens it.
  static List<VoxelBox>? _opened(TerrainBlockState state) {
    final Map<String, String> of = state.properties;
    final VoxelOpening? kind = Voxel.opening(state.key);
    final String? facing = of['facing'];
    if (kind == null || facing == null || of['open'] == 'true' || kind == VoxelOpening.trapdoor && of['half'] != 'top') return null;
    return Voxel.openShape(kind, facing, rightHinge: kind == VoxelOpening.door && of['hinge'] == 'right');
  }
}
