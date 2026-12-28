/// Where a body comes to rest over a place, as `BodyTerrain` on the server
/// finds it.
library;

import 'dart:math' as math;

import 'motion_check.dart';
import 'place.dart';
import 'voxel.dart';

enum RestKind { ground, swim, none, blocked, hazard, unknown, tooLarge }

final class Rest {
  const Rest(this.kind, this.feet);

  final RestKind kind;
  final double feet;

  bool get usable => kind == RestKind.ground || kind == RestKind.swim;
}

/// Just under one block: what a body steps up inside the block it is sent to.
const double withinBlock = 1 - 0.0001;

/// How far above a buried goal a stuck body looks for room.
const int _stuckLift = 10;

final class BodyTerrain {
  const BodyTerrain({required this.width, required this.height, required this.swims, required this.read});

  final double width, height;
  final bool swims;
  final VoxelReader read;

  /// The surface under [x], [z] at most [climb] above and [drop] below
  /// [feet]. [hazards] lets a body stay in fire it already stands in.
  Rest rest(double x, double z, double feet, {required double climb, required double drop, bool hazards = false}) {
    final double half = width / 2;
    final int minX = (x - half + motionEpsilon).floor(), maxX = (x + half - motionEpsilon).floor();
    final int minZ = (z - half + motionEpsilon).floor(), maxZ = (z + half - motionEpsilon).floor();
    final int minY = (feet - drop - 1 - motionEpsilon).ceil() - 1;
    final int maxY = math.max((feet + climb + height - motionEpsilon).floor(), (feet + climb + motionEpsilon).floor() + 1);
    if ((maxX - minX + 1) * (maxY - minY + 1) * (maxZ - minZ + 1) > motionCells) return Rest(RestKind.tooLarge, feet);
    final _Column column = _Column(x, z, half, height, minX, maxX, minZ, maxZ, maxY);
    for (int y = maxY; y >= minY; y--) {
      final List<Voxel> layer = <Voxel>[];
      for (int cx = minX; cx <= maxX; cx++) {
        for (int cz = minZ; cz <= maxZ; cz++) {
          final Voxel? cell = read(cx, y, cz);
          // The lowest layer may lie below the world, where there is nothing.
          if (cell == null && y != minY) return Rest(RestKind.unknown, feet);
          layer.add(cell ?? Voxel.air);
        }
      }
      column.add(layer);
      final Rest? settled = _decide(column, feet, climb, drop, hazards, y == minY);
      if (settled != null) return settled;
    }
    throw StateError('A complete read always decides');
  }

  /// The surface on top of block [y].
  Rest onTop(double x, double z, int y) => rest(x, z, y + 1, climb: withinBlock, drop: 0);

  /// Where a body sent to block [y] stands: ground in it or the block below,
  /// otherwise on top of it.
  Rest footing(double x, double z, int y) {
    final Rest found = rest(x, z, y.toDouble(), climb: withinBlock, drop: 1);
    if (found.usable || found.kind == RestKind.unknown) return found;
    final Rest top = onTop(x, z, y);
    return top.usable ? top : found;
  }

  /// Null while a lower layer could still change the answer.
  Rest? _decide(_Column column, double feet, double climb, double drop, bool hazards, bool complete) {
    final double settledAbove = complete ? double.negativeInfinity : column.low + 0.5 + motionEpsilon;
    final double ceiling = feet + climb + motionEpsilon, floor = feet - drop - motionEpsilon;
    final double lowest = swims ? math.min(feet - drop, floor.floorToDouble()) : feet - drop;
    for (final _Slab box in column.boxes) {
      if (!box.climbable && overlaps(box.bottom, box.top, lowest, lowest + height) && overlaps(box.bottom, box.top, feet + climb, feet + climb + height)) {
        return Rest(RestKind.blocked, feet);
      }
    }
    final List<double> tops = <double>{
      for (final _Slab box in column.boxes)
        if (box.top <= ceiling && box.top >= floor) box.top,
    }.toList()..sort((double a, double b) => b.compareTo(a));
    for (final double top in tops) {
      if (top <= settledAbove) return null;
      if (!column.clear(top)) {
        if (top <= feet + motionEpsilon) return Rest(RestKind.blocked, top);
        continue;
      }
      if (!hazards && column.hazard(top)) return Rest(RestKind.hazard, top);
      if (!column.water((top + height - motionEpsilon).floor())) return Rest(RestKind.ground, top);
      return swims ? _surface(column, feet, climb, drop, hazards) : Rest(RestKind.blocked, top);
    }
    if (!complete) {
      if (!swims) return null;
      final Rest swim = _surface(column, feet, climb, drop, hazards);
      return swim.kind == RestKind.swim && _submerged(column, (feet - drop + height - motionEpsilon).floor(), swim.feet.toInt()) ? swim : null;
    }
    if (swims) {
      final Rest swim = _surface(column, feet, climb, drop, hazards);
      if (swim.kind != RestKind.none) return swim;
    }
    return Rest(tops.isEmpty ? RestKind.none : RestKind.blocked, feet);
  }

  /// Whether no ground still unread could keep the head above [surface].
  bool _submerged(_Column column, int from, int surface) {
    if ((column.low + 0.5 + height - motionEpsilon).floor() > surface) return false;
    for (int y = from; y <= surface; y++) {
      if (y < column.low || !column.water(y)) return false;
    }
    return true;
  }

  /// The bottom of the highest water block with an open top.
  Rest _surface(_Column column, double feet, double climb, double drop, bool hazards) {
    final int lowest = math.max(column.low, (feet - drop - motionEpsilon).floor());
    for (int y = (feet + climb + motionEpsilon).floor(); y >= lowest; y--) {
      if (!column.water(y) || column.water(y + 1)) continue;
      if (!column.clear(y.toDouble())) return Rest(RestKind.blocked, y.toDouble());
      if (!hazards && column.hazard(y.toDouble())) return Rest(RestKind.hazard, y.toDouble());
      return Rest(RestKind.swim, y.toDouble());
    }
    return Rest(RestKind.none, feet);
  }

  /// Where a stuck body on its way to [goal] is put.
  Place stuckTarget(Place goal) {
    final int block = goal.y.floor();
    Rest found = footing(goal.x, goal.z, block);
    for (int lift = 1; !found.usable && found.kind != RestKind.unknown && lift < _stuckLift; lift++) {
      found = onTop(goal.x, goal.z, block + lift);
    }
    return found.usable ? Place(goal.x, found.feet, goal.z) : goal;
  }
}

/// The bottom and top of a box under a body.
typedef _Slab = ({double bottom, double top, bool climbable});

/// The layers read so far, from the top down.
final class _Column {
  _Column(this.x, this.z, this.half, this.height, this.minX, this.maxX, this.minZ, this.maxZ, this.maxY) : low = maxY + 1;

  final double x, z, half, height;
  final int minX, maxX, minZ, maxZ, maxY;
  final List<List<Voxel>> _layers = <List<Voxel>>[];
  final List<_Slab> boxes = <_Slab>[];
  int low;

  void add(List<Voxel> layer) {
    _layers.add(layer);
    low--;
    int at = 0;
    for (int cx = minX; cx <= maxX; cx++) {
      for (int cz = minZ; cz <= maxZ; cz++) {
        final Voxel cell = layer[at++];
        for (final VoxelBox box in cell.boxes) {
          if (overlaps(cx + box.minX, cx + box.maxX, x - half, x + half) && overlaps(cz + box.minZ, cz + box.maxZ, z - half, z + half)) {
            boxes.add((bottom: low + box.minY, top: low + box.maxY, climbable: cell.climbable));
          }
        }
      }
    }
  }

  bool clear(double feet) =>
      (feet + height - motionEpsilon).floor() <= maxY && !boxes.any((_Slab box) => !box.climbable && overlaps(box.bottom, box.top, feet, feet + height));

  bool hazard(double feet) {
    final int top = math.min(maxY, (feet + height - motionEpsilon).floor());
    for (int y = math.max(low, (feet - 0.01).floor()); y <= top; y++) {
      if (_layers[maxY - y].any((Voxel cell) => cell.hazard)) return true;
    }
    return false;
  }

  bool water(int y) => y >= low && y <= maxY && _layers[maxY - y].any((Voxel cell) => cell.water);
}
