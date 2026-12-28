/// Where a sitting, lying or spinning body is drawn, as `RestingPlacement` on
/// the server.
library;

import 'dart:math' as math;

import '../../mc/npc/npc_look.dart';
import 'motion_check.dart';
import 'place.dart';
import 'voxel.dart';

const double _seatLift = 0.025, _layLift = 0.1125, _bellyflopDrop = 0.19;

/// How far a seat on a stair moves from the middle to the open side.
const double _stairInset = 0.123;

/// How far from the feet a surface may be to rest on it.
const double _reach = 0.6;

/// A place to sit; on a stair it fixes the [yaw].
typedef RestSeat = ({Place at, double? yaw});

/// The seat under [feet]; the feet themselves where there is nothing to sit
/// on or no block is known.
RestSeat restSeat(Place feet, VoxelReader read) {
  final int x = feet.x.floor(), y = feet.y.floor(), z = feet.z.floor();
  final Voxel? at = read(x, y, z), below = read(x, y - 1, z);
  if (at == null || below == null) return (at: feet, yaw: null);
  return _on(at, x, y, z, feet) ?? _on(below, x, y - 1, z, feet) ?? (at: feet, yaw: null);
}

RestSeat? _on(Voxel cell, int x, int y, int z, Place feet) {
  if (cell.boxes.isEmpty || cell.climbable) return null;
  final RestSeat? stair = _stair(cell, x, y, z);
  if (stair != null) return stair;
  final double surface = y + cell.boxes.map((VoxelBox box) => box.maxY).reduce(math.max);
  return (surface - feet.y).abs() > _reach ? null : (at: Place(feet.x, surface + _seatLift, feet.z), yaw: null);
}

/// The lower step of an upright stair: every quarter of the block rises to half
/// its height or to the top, and both occur.
RestSeat? _stair(Voxel cell, int x, int y, int z) {
  int low = 0, dx = 0, dz = 0;
  for (final double quarterX in const <double>[0.25, 0.75]) {
    for (final double quarterZ in const <double>[0.25, 0.75]) {
      final double top = _column(cell, quarterX, quarterZ);
      if ((top - 0.5).abs() < motionEpsilon) {
        low++;
        dx += quarterX < 0.5 ? -1 : 1;
        dz += quarterZ < 0.5 ? -1 : 1;
      } else if ((top - 1).abs() > motionEpsilon) {
        return null;
      }
    }
  }
  if (low == 0 || low == 4) return null;
  final int sideX = dx.sign, sideZ = dz.sign;
  return (at: Place(x + 0.5 + _stairInset * sideX, y + 0.5 + _seatLift, z + 0.5 + _stairInset * sideZ), yaw: math.atan2(-sideX, sideZ) * 180 / math.pi);
}

/// How high the block rises without a gap from its floor at a point of it.
double _column(Voxel cell, double x, double z) {
  double top = 0;
  for (bool grew = true; grew;) {
    grew = false;
    for (final VoxelBox box in cell.boxes) {
      if (box.minX <= x && x <= box.maxX && box.minZ <= z && z <= box.maxZ && box.minY <= top + motionEpsilon && box.maxY > top + motionEpsilon) {
        top = box.maxY;
        grew = true;
      }
    }
  }
  return top;
}

/// Where a body stands and looks.
typedef Stance = ({Place at, double yaw, double head, double pitch});

/// How a body in [pose] standing as [base] is drawn; [seat] is what a sitting
/// one sits on.
Stance restingStance(NpcPose pose, Stance base, {required double scale, RestSeat? seat}) => switch (pose) {
  NpcPose.sitting => seat == null ? base : (at: seat.at, yaw: seat.yaw ?? base.yaw, head: seat.yaw ?? base.head, pitch: base.pitch),
  NpcPose.sleeping => (at: base.at + Place(0, _layLift * scale, 0), yaw: base.yaw, head: base.head, pitch: base.pitch),
  NpcPose.bellyflop => (at: base.at - Place(0, _bellyflopDrop * scale, 0), yaw: base.yaw, head: base.head, pitch: 0),
  NpcPose.spinning => (at: base.at, yaw: base.yaw, head: base.head, pitch: -90),
  _ => base,
};
