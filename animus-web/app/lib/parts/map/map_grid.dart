import 'dart:math' as math;
import 'dart:typed_data';

import '../../host/pixels.dart';
import '../../host/slots.dart';
import '../../logic/npc/route_model.dart' show RouteBounds, RouteNode;
import '../../logic/terrain/terrain_data.dart' show terrainTileSize;
import 'map_camera.dart';
import 'route_terrain.dart' show RouteTile;

/// The least pixels between two lines, and between two numbers.
const double _lineRoom = 14, _wordRoom = 64;

/// How many blocks lie between two lines of the grid.
int gridStep(double scale) {
  int step = 1;
  while (step * scale < _lineRoom && step < 1 << 16) {
    step *= 2;
  }
  return step;
}

/// Lines on whole blocks over all that [camera] shows, with the numbers of
/// some of them along the left and the lower edge.
List<DrawnShape> gridShapes(MapCamera camera, {required int line, required int axis, required int ink, required int ground}) {
  final double scale = camera.view.scale;
  final int step = gridStep(scale);
  int worded = step;
  while (worded * scale < _wordRoom) {
    worded *= 2;
  }
  final (double left, double top) = camera.at(0, 0);
  final (double right, double bottom) = camera.at(camera.width, camera.height);
  final int firstX = (left / step).ceil() * step, firstZ = (top / step).ceil() * step;
  return <DrawnShape>[
    for (int x = firstX; x <= right; x += step) DrawnLine(<(double, double)>[(x.toDouble(), top), (x.toDouble(), bottom)], x == 0 ? axis : line, width: 1),
    for (int z = firstZ; z <= bottom; z += step) DrawnLine(<(double, double)>[(left, z.toDouble()), (right, z.toDouble())], z == 0 ? axis : line, width: 1),
    for (int x = (left / worded).ceil() * worded; x <= right; x += worded)
      // A number that the edge would cut stays away.
      if ((right - x) * scale > 34) DrawnText('$x', x.toDouble(), bottom, ink, size: 10, dx: 4, dy: -8, halo: ground),
    for (int z = (top / worded).ceil() * worded; z <= bottom; z += worded)
      // The corner belongs to the numbers of the lower edge.
      if ((z - top) * scale > 14 && (bottom - z) * scale > 24) DrawnText('$z', left, z.toDouble(), ink, size: 10, dx: 4, dy: -7, halo: ground),
  ];
}

/// The widest picture of the ground. A longer route loses detail instead.
const int _widest = 1536;

/// The tiles of the ground as one picture, or null without any.
DrawnGround? groundOf(List<RouteTile> tiles) {
  if (tiles.isEmpty) return null;
  int minX = tiles.first.x, minZ = tiles.first.z, maxX = minX, maxZ = minZ;
  for (final RouteTile tile in tiles) {
    minX = math.min(minX, tile.x);
    minZ = math.min(minZ, tile.z);
    maxX = math.max(maxX, tile.x + terrainTileSize);
    maxZ = math.max(maxZ, tile.z + terrainTileSize);
  }
  int coarse = 1;
  while (math.max(maxX - minX, maxZ - minZ) ~/ coarse > _widest) {
    coarse *= 2;
  }
  final int width = (maxX - minX) ~/ coarse, height = (maxZ - minZ) ~/ coarse;
  final Uint32List out = Uint32List(width * height);
  for (final RouteTile tile in tiles) {
    final Uint32List pixels = Uint32List.sublistView(tile.picture.rgba);
    for (int z = 0; z < terrainTileSize; z += coarse) {
      final int row = ((tile.z - minZ + z) ~/ coarse) * width + (tile.x - minX) ~/ coarse;
      for (int x = 0; x < terrainTileSize; x += coarse) {
        out[row + x ~/ coarse] = pixels[z * terrainTileSize + x];
      }
    }
  }
  return DrawnGround(Pixels(width, height, Uint8List.sublistView(out)), minX.toDouble(), minZ.toDouble(), (maxX - minX).toDouble(), (maxZ - minZ).toDouble());
}

/// All places of a map with room around them.
RouteBounds areaAround(List<(double, double)> places) => RouteBounds.around(const <RouteNode>[], extra: places);
