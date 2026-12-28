/// The blocks a stage draws along a path: every chunk slice within the
/// radius of the path's points and legs ([terrainPathPlan]), 32 blocks tall
/// around the path beside it and read from a taller slice on the slice grid
/// ([terrainSliceFor]). Slices arrive at the client's pace, nearest the start
/// of the path first; a long path shows what has arrived every
/// [terrainWindowBatch] slices. Loads run one at a time per window; a newer
/// request makes an older one's result stale and it is dropped.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' show Ground;

import '../../logic/motion/voxel.dart' show VoxelWorld;
import '../../logic/terrain/terrain_data.dart';
import '../../logic/terrain/terrain_path.dart';
import '../../logic/terrain/terrain_snap.dart';
import '../../logic/terrain/terrain_volume.dart';
import '../../mc/terrain/ground_voxels.dart' show TerrainVoxels;
import '../../mc/terrain/terrain_ground.dart';
import '../../services/model_pack.dart';
import '../../services/terrain/terrain_assets.dart';
import '../../services/terrain/terrain_client.dart';

/// Radii the stage and the 3D route view offer, blocks.
const List<int> terrainRadii = <int>[8, 16, 24];

/// Slices a long load shows at a time while the rest arrive.
const int terrainWindowBatch = 32;

/// The land of a window and what it knows, for drawing and for snapping.
final class TerrainWindowResult {
  TerrainWindowResult({
    required this.ground,
    required this.volume,
    required this.voxels,
    required this.chunks,
    required this.unloaded,
    required this.forbidden,
    required this.truncated,
    required this.fullStates,
  });

  final Ground ground;
  final TerrainVolume volume;

  /// The same blocks for what walks through them.
  final VoxelWorld voxels;

  /// Chunk slices asked for, and how many came back unloaded or forbidden.
  final int chunks;
  final int unloaded;
  final int forbidden;

  /// True when the path needs more slices than one view asks for.
  final bool truncated;
  final bool fullStates;
}

/// A [TerrainLookup] over one window's volume.
final class TerrainVolumeLookup implements TerrainLookup {
  const TerrainVolumeLookup(this.volume);

  final TerrainVolume volume;

  @override
  TerrainColumn? column(int x, int z) => null;

  @override
  String? state(int x, int y, int z) => volume.stateAt(x, y, z);
}

final class TerrainWindow {
  TerrainWindow(this._pack);

  final ModelPack _pack;
  int _generation = 0;

  /// Reads [plan] in [world] as land whose origin is the block [origin].
  /// [onPart] gets what has arrived while a long load goes on. Null when a
  /// newer load started.
  Future<TerrainWindowResult?> load(TerrainClient client, String world, TerrainPathPlan plan, {required (int, int, int) origin, void Function(TerrainWindowResult part)? onPart}) async {
    final int generation = ++_generation;
    final TerrainAssets assets = await TerrainAssets.load(_pack);
    Future<TerrainSlice?> read(TerrainPathChunk chunk) {
      final ({int y, int height}) slice = terrainSliceFor(chunk);
      return client.slice(world, chunk.cx, chunk.cz, slice.y, slice.height);
    }

    final List<Future<TerrainSlice?>> asked = plan.chunks.map(read).toList();
    final List<TerrainSlice?> slices = <TerrainSlice?>[];
    for (int start = 0; start < asked.length; start += terrainWindowBatch) {
      slices.addAll(await Future.wait(asked.sublist(start, math.min(start + terrainWindowBatch, asked.length))));
      if (generation != _generation) return null;
      if (slices.length < asked.length) onPart?.call(_land(slices, plan, assets, origin));
    }
    return generation == _generation ? _land(slices, plan, assets, origin) : null;
  }

  /// The land of [slices], the first ones of [plan]'s chunks.
  static TerrainWindowResult _land(List<TerrainSlice?> slices, TerrainPathPlan plan, TerrainAssets assets, (int, int, int) origin) {
    const int height = terrainPathBelow + terrainPathAbove;
    final TerrainVolume volume = TerrainVolume();
    for (final (int index, TerrainSlice? slice) in slices.indexed) {
      if (slice == null || slice.state != TerrainChunkState.ok) continue;
      // The slice reaches past the layers drawn; draw only those.
      final int bottom = plan.chunks[index].y;
      volume.add(slice, keep: plan.covers, minY: bottom, maxY: bottom + height);
    }
    return TerrainWindowResult(
      ground: TerrainGround(volume, assets.models, x: origin.$1, y: origin.$2, z: origin.$3).build(),
      volume: volume,
      voxels: TerrainVoxels(volume, assets.models),
      chunks: slices.length,
      unloaded: slices.where((TerrainSlice? slice) => slice == null || slice.state == TerrainChunkState.unloaded).length,
      forbidden: slices.where((TerrainSlice? slice) => slice?.state == TerrainChunkState.forbidden).length,
      truncated: plan.truncated,
      fullStates: assets.fullStates,
    );
  }

  /// Drops any load still running.
  void cancel() => _generation++;
}
