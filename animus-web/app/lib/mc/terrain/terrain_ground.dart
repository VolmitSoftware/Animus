/// The ground of a stage: grass as far as one sees, or the blocks a server
/// sent with land of the same kind around them.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/terrain/terrain_data.dart';
import '../../logic/terrain/terrain_volume.dart';
import '../assets/mc_tint.dart';
import '../assets/mc_uv.dart';
import 'terrain_models.dart';

const String _grass = 'grass_block';

/// Grass with its surface at 0.
Ground meadow(TerrainModels models) => Ground(
      blocks: _Meadow(models),
      box: const BlockBox(-8, -1, -8, 8, 0, 8),
      sheets: TerrainModels.sheets,
      plain: _plain(models, _grass, 0),
    );

final class _Meadow implements BlockVolume {
  _Meadow(this.models);

  final TerrainModels models;

  @override
  StageBlock? blockAt(int x, int y, int z) => y < 0 ? models.turned(_grass, x, y, z) : null;
}

/// The land around a box, all of [state]'s upper side.
GroundPlain? _plain(TerrainModels models, String state, double y) {
  final BlockQuad? top = models.of(state).quads.where((BlockQuad quad) => quad.face == Face.up && quad.sheet == 0).firstOrNull;
  if (top == null) return null;
  final List<double> uvs = top.uvs;
  return GroundPlain(
    tile: <double>[math.min(uvs[0], uvs[4]), math.min(uvs[1], uvs[5]), math.max(uvs[0], uvs[4]), math.max(uvs[1], uvs[5])],
    texture: mcBlockSheet,
    tint: state == _grass ? mcTintGrass : top.colour,
    y: y,
    turned: models.turns(state),
  );
}

/// The blocks of a server as places of a stage whose origin is the block
/// ([x], [y], [z]) of the world.
final class TerrainGround implements BlockVolume {
  TerrainGround(this.volume, this.models, {required this.x, required this.y, required this.z}) {
    for (final String state in volume.palette) {
      final TerrainBlockState read = TerrainBlockState.parse(state);
      final String? fluid = TerrainModels.fluidOf(read);
      _blocks.add(models.of(state));
      _fluids.add(fluid);
    }
    _measure();
  }

  final TerrainVolume volume;
  final TerrainModels models;
  final int x, y, z;
  final List<StageBlock> _blocks = <StageBlock>[];
  final List<String?> _fluids = <String?>[];

  /// Blocks further off than this are left out: the box and its light grow
  /// with the square of a long route.
  static const int _reach = 96;

  late final BlockBox box;

  /// Where the land around the blocks begins, and what it is made of.
  late final int edge;
  late final String surface;

  void _measure() {
    int minX = 0, minZ = 0, maxX = 1, maxZ = 1, minY = 0, maxY = 1;
    int? nearest;
    int height = 0;
    String kind = _grass;
    for (final (int cx, int cz) in volume.chunks) {
      final TerrainColumnRange range = volume.column(cx, cz)!;
      minY = math.min(minY, range.y - y);
      for (int bz = cz * 16; bz < cz * 16 + 16; bz++) {
        for (int bx = cx * 16; bx < cx * 16 + 16; bx++) {
          if ((bx - x).abs() > _reach || (bz - z).abs() > _reach) continue;
          final int? top = _top(range, bx, bz);
          if (top == null) continue;
          minX = math.min(minX, bx - x);
          maxX = math.max(maxX, bx - x + 1);
          minZ = math.min(minZ, bz - z);
          maxZ = math.max(maxZ, bz - z + 1);
          maxY = math.max(maxY, _highest(range, bx, bz) - y + 1);
          final bool atEdge = <(int, int)>[(1, 0), (-1, 0), (0, 1), (0, -1)].any(((int, int) by) => !_known(bx + by.$1, bz + by.$2));
          if (!atEdge) continue;
          final int distance = (bx - x) * (bx - x) + (bz - z) * (bz - z);
          if (nearest != null && distance >= nearest) continue;
          nearest = distance;
          height = top - y + 1;
          kind = volume.stateAt(bx, top, bz)!.replaceFirst('minecraft:', '');
        }
      }
    }
    // One more around, which closes the land beside a lower edge.
    box = BlockBox(minX - 1, minY, minZ - 1, maxX + 1, math.max(maxY, minY + 1), maxZ + 1);
    edge = height;
    surface = models.of(kind).full ? kind : _grass;
  }

  /// The highest block of a column that is ground or water.
  int? _top(TerrainColumnRange range, int bx, int bz) {
    for (int by = range.y + range.height - 1; by >= range.y; by--) {
      final int index = volume.indexAt(bx, by, bz);
      if (index == terrainUnknownCell) return null;
      if (_blocks[index].full || _fluids[index] != null) return by;
    }
    return range.y;
  }

  int _highest(TerrainColumnRange range, int bx, int bz) {
    for (int by = range.y + range.height - 1; by >= range.y; by--) {
      final int index = volume.indexAt(bx, by, bz);
      if (index != terrainUnknownCell && _blocks[index].quads.isNotEmpty) return by;
    }
    return range.y;
  }

  bool _known(int bx, int bz) {
    final TerrainColumnRange? range = volume.column(terrainFloorDiv(bx, 16), terrainFloorDiv(bz, 16));
    return range != null && volume.indexAt(bx, range.y, bz) != terrainUnknownCell;
  }

  @override
  StageBlock? blockAt(int bx, int by, int bz) {
    final int wx = bx + x, wy = by + y, wz = bz + z;
    final int index = volume.indexAt(wx, wy, wz);
    if (index == terrainUnknownCell) return _known(wx, wz) ? _under(wx, wy, wz) : _around(bx, by, bz);
    final String? fluid = _fluids[index];
    if (fluid != null) {
      final int above = volume.indexAt(wx, wy + 1, wz);
      if (above != terrainUnknownCell && _fluids[above] == fluid) return models.of(volume.palette[index], above: true);
    }
    final StageBlock block = _blocks[index];
    if (block.quads.isEmpty) return null;
    return block.full ? models.turned(volume.palette[index], bx, by, bz) : block;
  }

  /// Below what was sent there is stone.
  StageBlock? _under(int wx, int wy, int wz) {
    final TerrainColumnRange range = volume.column(terrainFloorDiv(wx, 16), terrainFloorDiv(wz, 16))!;
    return wy < range.y ? models.of('stone') : null;
  }

  /// A column nobody sent is part of the land around.
  StageBlock? _around(int bx, int by, int bz) {
    if (by >= edge) return null;
    if (by == edge - 1) return models.turned(surface, bx, by, bz);
    return models.of(by >= edge - 4 && surface == _grass ? 'dirt' : 'stone');
  }

  Ground build() => Ground(blocks: this, box: box, sheets: TerrainModels.sheets, plain: _plain(models, surface, edge.toDouble()));
}
