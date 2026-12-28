/// Whether a body fits along a straight move, as `MotionValidator` on the
/// server checks it.
library;

import 'dart:math' as math;

import 'place.dart';
import 'voxel.dart';

/// What a move goes through. Ground allows wading; climb ends on something or
/// holding on.
enum MotionMedium { ground, air, water, amphibiousAir, climb }

enum MotionStatus { clear, blocked, hazard, unknown, unsupported, tooLarge }

const double motionEpsilon = 0.000001;

/// The longest move checked at once, and the most blocks one check reads.
const double motionSegment = 2;
const int motionCells = 4096;

/// How far beside a moving body a surface still holds it.
const double _bridge = 0.125;
const double _touch = 0.01;

bool overlaps(double min, double max, double low, double high) => min < high - motionEpsilon && max > low + motionEpsilon;

/// Checks the move of a body [width] wide and [height] high from [from] to
/// [to].
MotionStatus checkMotion(Place from, Place to, double width, double height, MotionMedium medium, VoxelReader read, {bool support = false}) {
  final double length = from.distance(to);
  if (width <= 0 || width > 4 || height <= 0 || height > 8 || length > motionSegment + motionEpsilon) return MotionStatus.unsupported;
  final double half = width / 2;
  final double lowX = math.min(from.x, to.x) - half, highX = math.max(from.x, to.x) + half;
  final double lowZ = math.min(from.z, to.z) - half, highZ = math.max(from.z, to.z) + half;
  final double lowY = math.min(from.y, to.y), highY = math.max(from.y, to.y) + height;
  final double reach = length > motionEpsilon ? _bridge : 0;
  final int minX = (lowX - reach + motionEpsilon).floor(), maxX = (highX + reach - motionEpsilon).floor();
  final int minZ = (lowZ - reach + motionEpsilon).floor(), maxZ = (highZ + reach - motionEpsilon).floor();
  // The layer under the feet holds the body, and its boxes may rise half a block.
  final int minY = (lowY + motionEpsilon).floor() - 1, maxY = (highY - motionEpsilon).floor();
  final int sizeX = maxX - minX + 1, sizeY = maxY - minY + 1, sizeZ = maxZ - minZ + 1;
  if (sizeX * sizeY * sizeZ > motionCells) return MotionStatus.tooLarge;
  final List<Voxel> cells = List<Voxel>.filled(sizeX * sizeY * sizeZ, Voxel.air);
  for (int x = minX; x <= maxX; x++) {
    for (int z = minZ; z <= maxZ; z++) {
      for (int y = maxY; y >= minY; y--) {
        final Voxel? cell = read(x, y, z);
        if (cell == null && y != minY) return MotionStatus.unknown;
        cells[((y - minY) * sizeZ + z - minZ) * sizeX + x - minX] = cell ?? Voxel.air;
      }
    }
  }
  final _Region region = _Region(minX, minY, minZ, sizeX, sizeZ, cells);
  for (int x = minX; x <= maxX; x++) {
    for (int z = minZ; z <= maxZ; z++) {
      for (int y = minY; y <= maxY; y++) {
        final Voxel cell = region.at(x, y, z);
        if (!cell.climbable) {
          for (final VoxelBox box in cell.boxes) {
            if (overlaps(x + box.minX, x + box.maxX, lowX, highX) &&
                overlaps(z + box.minZ, z + box.maxZ, lowZ, highZ) &&
                overlaps(y + box.minY, y + box.maxY, lowY, highY) &&
                !(_depth(x, y, z, box, to, half, height) < _depth(x, y, z, box, from, half, height) - motionEpsilon)) {
              return MotionStatus.blocked;
            }
          }
        }
        if (medium == MotionMedium.air && cell.water && overlaps(y.toDouble(), y + 1, lowY, highY)) return MotionStatus.blocked;
      }
    }
  }
  final Set<int> after = region.hazards(to, half, height);
  if (after.isNotEmpty && (length <= motionEpsilon || !region.hazards(from, half, height).containsAll(after))) return MotionStatus.hazard;
  final bool walks = medium == MotionMedium.ground || medium == MotionMedium.climb;
  if (walks && region.water(to, half, (to.y + height - motionEpsilon).floor())) return MotionStatus.blocked;
  final bool supported = region.supported(to, half + reach);
  if (supported) return MotionStatus.clear;
  final bool holds = walks && region.holds(to, half);
  if (support && !(medium == MotionMedium.ground && holds)) return MotionStatus.blocked;
  if (medium == MotionMedium.climb && !holds) return MotionStatus.blocked;
  if (medium == MotionMedium.water && !region.water(to, half, (to.y + motionEpsilon).floor())) return MotionStatus.blocked;
  return MotionStatus.clear;
}

/// How deep a body at [feet] is inside [box], up and down. One already inside
/// may leave it.
double _depth(int x, int y, int z, VoxelBox box, Place feet, double half, double height) {
  if (!overlaps(x + box.minX, x + box.maxX, feet.x - half, feet.x + half) || !overlaps(z + box.minZ, z + box.maxZ, feet.z - half, feet.z + half)) return 0;
  return math.max(0, math.min(y + box.maxY, feet.y + height) - math.max(y + box.minY, feet.y));
}

final class _Region {
  const _Region(this.minX, this.minY, this.minZ, this.sizeX, this.sizeZ, this.cells);

  final int minX, minY, minZ, sizeX, sizeZ;
  final List<Voxel> cells;

  int _index(int x, int y, int z) => ((y - minY) * sizeZ + z - minZ) * sizeX + x - minX;
  Voxel at(int x, int y, int z) => cells[_index(x, y, z)];

  /// Whether [test] holds for a column under a body [half] wide to each side.
  bool _any(Place feet, double half, bool Function(int x, int z) test) {
    final int toX = (feet.x + half - motionEpsilon).floor(), toZ = (feet.z + half - motionEpsilon).floor();
    for (int x = (feet.x - half + motionEpsilon).floor(); x <= toX; x++) {
      for (int z = (feet.z - half + motionEpsilon).floor(); z <= toZ; z++) {
        if (test(x, z)) return true;
      }
    }
    return false;
  }

  Set<int> hazards(Place feet, double half, double height) {
    final Set<int> touched = <int>{};
    final int from = math.max(minY, (feet.y - _touch).floor()), to = (feet.y + height - motionEpsilon).floor();
    _any(feet, half, (int x, int z) {
      for (int y = from; y <= to; y++) {
        if (at(x, y, z).hazard) touched.add(_index(x, y, z));
      }
      return false;
    });
    return touched;
  }

  bool water(Place feet, double half, int y) => _any(feet, half, (int x, int z) => at(x, y, z).water);

  bool holds(Place feet, double half) {
    final int y = (feet.y + motionEpsilon).floor();
    return _any(feet, half, (int x, int z) => at(x, y, z).climbable);
  }

  bool supported(Place feet, double half) {
    final int from = math.max(minY, (feet.y - 1.5 + motionEpsilon).floor()), to = (feet.y + motionEpsilon).floor();
    return _any(feet, half, (int x, int z) {
      for (int y = from; y <= to; y++) {
        for (final VoxelBox box in at(x, y, z).boxes) {
          if ((y + box.maxY - feet.y).abs() <= motionEpsilon &&
              overlaps(x + box.minX, x + box.maxX, feet.x - half, feet.x + half) &&
              overlaps(z + box.minZ, z + box.maxZ, feet.z - half, feet.z + half)) {
            return true;
          }
        }
      }
      return false;
    });
  }
}
