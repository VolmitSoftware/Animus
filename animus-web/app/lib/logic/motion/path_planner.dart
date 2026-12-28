/// The way over blocks between two places, as `PathPlanner` on the server
/// finds it.
library;

import 'dart:math' as math;

import 'body_terrain.dart';
import 'frontier.dart';
import 'maneuver.dart';
import 'motion_check.dart';
import 'movement_profile.dart';
import 'place.dart';
import 'voxel.dart';

/// `partial` ends at the reachable place nearest to a goal out of reach.
enum PathStatus { found, partial, unreachable, budgetExhausted, unavailableTerrain }

enum PathMotion { start, walk, step, jump, fall, swim, fly, climb }

/// The block a body's feet are in.
typedef BlockAt = ({int x, int y, int z});

BlockAt blockAt(Place place) => (x: place.x.floor(), y: place.y.floor(), z: place.z.floor());

double _blocks(BlockAt a, BlockAt b) => blocksAcross((a.x - b.x).toDouble(), (a.y - b.y).toDouble(), (a.z - b.z).toDouble());

/// One place of rest: its block, the height of the feet and the highest point
/// of the move that reached it.
final class PathStep {
  const PathStep(this.block, this.y, this.peak, this.motion, {this.swimming = false});

  final BlockAt block;
  final double y, peak;
  final PathMotion motion;
  final bool swimming;

  Place get place => Place(block.x + 0.5, y, block.z + 0.5);
}

/// How much one search may do.
final class PathLimits {
  const PathLimits({this.visited = 4096, this.frontier = 4096, this.length = 256, this.partial = false});

  final int visited, frontier, length;

  /// Whether a goal out of reach gives the way to the nearest place.
  final bool partial;
}

final class PathPlan {
  const PathPlan(this.status, {this.steps = const <PathStep>[], this.visited = 0, this.open = false});

  final PathStatus status;
  final List<PathStep> steps;
  final int visited;

  /// Whether a look at more blocks may still find a way.
  final bool open;

  /// The steps still ahead of a body at [at].
  List<PathStep> ahead(Place at) {
    int nearest = 0;
    double best = double.infinity;
    for (int index = 0; index < math.min(steps.length, 6); index++) {
      final double distance = steps[index].place.distance(at);
      if (distance < best) (best, nearest) = (distance, index);
    }
    return steps.sublist(math.min(nearest + 1, steps.length - 1));
  }
}

/// Finds the way of a body with [profile] from [start] to [goal] in [field].
PathPlan planPath(VoxelField field, BlockAt start, BlockAt goal, MovementProfile profile, {PathLimits limits = const PathLimits()}) {
  final _Search search = _Search(field, profile);
  final _Spot from = search.resolve(start, starts: true);
  // A partial search only aims at a goal outside the blocks read.
  final _Spot to = limits.partial && !field.contains(goal.x, goal.y, goal.z) ? _Spot.unknown : search.resolve(goal, starts: false);
  if (from.kind == _Kind.unknown || !limits.partial && to.kind == _Kind.unknown) return const PathPlan(PathStatus.unavailableTerrain, open: true);
  if (from.kind == _Kind.blocked || !limits.partial && to.kind == _Kind.blocked) return PathPlan(PathStatus.unreachable, open: search.unknown);
  final BlockAt origin = (x: start.x, y: _layer(from.y), z: start.z);
  final BlockAt? target = to.kind == _Kind.open ? (x: goal.x, y: _layer(to.y), z: goal.z) : null;
  final BlockAt aim = target ?? goal;
  final Frontier<_Node> frontier = Frontier<_Node>((_Node a, _Node b) => a.before(b));
  final Map<BlockAt, _Node> best = <BlockAt, _Node>{};
  final Set<BlockAt> closed = <BlockAt>{};
  final _Node initial = _Node(PathStep(origin, from.y, from.y, PathMotion.start, swimming: from.swimming), null, 0, _blocks(origin, aim), 1);
  _Node closest = initial;
  frontier.add(initial);
  best[origin] = initial;
  int visited = 0;
  bool shortened = false;

  PathPlan nearest({required bool open}) => !identical(closest, initial)
      ? PathPlan(PathStatus.partial, steps: closest.steps(), visited: visited, open: open || !field.complete)
      : PathPlan(field.complete ? PathStatus.unreachable : PathStatus.unavailableTerrain, visited: visited, open: open || !field.complete);
  PathPlan exhausted() => limits.partial ? nearest(open: true) : PathPlan(PathStatus.budgetExhausted, visited: visited, open: search.unknown);

  while (frontier.isNotEmpty) {
    final _Node current = frontier.takeFirst();
    if (!identical(best[current.step.block], current) || closed.contains(current.step.block)) continue;
    if (visited == limits.visited) return exhausted();
    visited++;
    closed.add(current.step.block);
    if (current.estimate < closest.estimate - motionEpsilon) closest = current;
    if (current.step.block == target) return PathPlan(PathStatus.found, steps: current.steps(), visited: visited, open: search.unknown);
    for (final PathStep edge in search.neighbours(current.step)) {
      if (closed.contains(edge.block)) continue;
      if (current.length + 1 > limits.length) {
        shortened = true;
        continue;
      }
      final double cost = current.cost + _blocks(current.step.block, edge.block);
      final _Node? prior = best[edge.block];
      if (prior != null && prior.cost <= cost) continue;
      if (frontier.length == limits.frontier) return exhausted();
      final _Node next = _Node(edge, current, cost, _blocks(edge.block, aim), current.length + 1);
      best[edge.block] = next;
      frontier.add(next);
    }
  }
  if (limits.partial) return nearest(open: shortened || search.unknown);
  final PathStatus ended = shortened
      ? PathStatus.budgetExhausted
      : search.unknown && !field.complete
      ? PathStatus.unavailableTerrain
      : PathStatus.unreachable;
  return PathPlan(ended, visited: visited, open: search.unknown);
}

int _layer(double y) => (y + motionEpsilon).floor();

final class _Node {
  const _Node(this.step, this.parent, this.cost, this.estimate, this.length);

  final PathStep step;
  final _Node? parent;
  final double cost, estimate;
  final int length;

  bool before(_Node other) {
    final double score = cost + estimate, against = other.cost + other.estimate;
    if (score != against) return score < against;
    if (estimate != other.estimate) return estimate < other.estimate;
    final BlockAt a = step.block, b = other.step.block;
    if (a.x != b.x) return a.x < b.x;
    if (a.y != b.y) return a.y < b.y;
    return a.z < b.z;
  }

  List<PathStep> steps() {
    final List<PathStep> found = <PathStep>[];
    for (_Node? node = this; node != null; node = node.parent) {
      found.add(node.step);
    }
    return found.reversed.toList();
  }
}

enum _Kind { open, blocked, unknown }

final class _Spot {
  const _Spot(this.kind, {this.y = 0, this.swimming = false});

  static const _Spot unknown = _Spot(_Kind.unknown), blocked = _Spot(_Kind.blocked);

  final _Kind kind;
  final double y;
  final bool swimming;
}

final class _Search {
  _Search(VoxelField field, this.profile)
    : read = profile.opensDoors ? ((int x, int y, int z) => field.at(x, y, z)?.whenOpen) : field.at,
      walks = profile.walks && !profile.flies;

  final MovementProfile profile;
  final VoxelReader read;

  /// Whether the body goes from column to column over surfaces.
  final bool walks;
  bool unknown = false;

  late final bool climbs = walks && profile.climbs;
  late final BodyTerrain terrain = BodyTerrain(width: profile.width, height: profile.height, swims: profile.swims, read: read);

  static Place _centre(BlockAt column, double y) => Place(column.x + 0.5, y, column.z + 0.5);
  static BlockAt _beside(BlockAt block, int dx, int dy, int dz) => (x: block.x + dx, y: block.y + dy, z: block.z + dz);

  MotionStatus _check(Place from, Place to, MotionMedium medium, {bool support = false}) {
    final MotionStatus status = checkMotion(from, to, profile.width, profile.height, medium, read, support: support);
    if (status == MotionStatus.unknown) unknown = true;
    return status;
  }

  Rest _rest(double x, double z, double feet, {required double climb, required double drop, bool hazards = false}) {
    final Rest rest = terrain.rest(x, z, feet, climb: climb, drop: drop, hazards: hazards);
    if (rest.kind == RestKind.unknown) unknown = true;
    return rest;
  }

  bool _climbable(BlockAt block) {
    final Voxel? cell = read(block.x, block.y, block.z);
    if (cell == null) unknown = true;
    return cell?.climbable ?? false;
  }

  /// Where a body sent to [block] rests. A goal may also name the block under
  /// the feet.
  _Spot resolve(BlockAt block, {required bool starts}) {
    final double y = block.y.toDouble();
    final Place at = _centre(block, y);
    if (!walks) {
      final MotionStatus here = _check(at, at, profile.flies ? MotionMedium.air : MotionMedium.water);
      if (here == MotionStatus.unknown) return _Spot.unknown;
      if (here == MotionStatus.clear || starts && here == MotionStatus.hazard) return _Spot(_Kind.open, y: y, swimming: !profile.flies);
      if (!profile.flies) return _Spot.blocked;
    }
    final Rest rest = _rest(at.x, at.z, y, climb: withinBlock, drop: 1, hazards: starts);
    if (rest.kind == RestKind.unknown) return _Spot.unknown;
    if (climbs && (!rest.usable || _layer(rest.feet) < block.y) && _climbable(block) && _check(at, at, MotionMedium.climb) == MotionStatus.clear) {
      return _Spot(_Kind.open, y: y);
    }
    if (!starts && !rest.usable) {
      final Rest top = terrain.onTop(at.x, at.z, block.y);
      if (top.kind == RestKind.unknown) {
        unknown = true;
        return _Spot.unknown;
      }
      if (top.usable) return _Spot(_Kind.open, y: top.feet, swimming: top.kind == RestKind.swim);
    }
    if (!rest.usable || _layer(rest.feet) < block.y - 1) return _Spot.blocked;
    return _Spot(_Kind.open, y: rest.feet, swimming: rest.kind == RestKind.swim);
  }

  List<PathStep> neighbours(PathStep from) => walks ? _around(from) : _afloat(from);

  /// The blocks around a flying or diving body.
  List<PathStep> _afloat(PathStep from) {
    final bool flies = profile.flies;
    final MotionMedium medium = flies ? MotionMedium.air : MotionMedium.water;
    final List<PathStep> found = <PathStep>[];
    for (int dx = -1; dx <= 1; dx++) {
      for (int dy = -1; dy <= 1; dy++) {
        for (int dz = -1; dz <= 1; dz++) {
          final int axes = dx.abs() + dy.abs() + dz.abs();
          if (axes == 0 || (!profile.diagonals || !flies) && axes != 1) continue;
          final BlockAt target = _beside(from.block, dx, dy, dz);
          final double y = target.y.toDouble();
          final Place end = _centre(target, y);
          if (_check(from.place, end, medium) == MotionStatus.clear) {
            found.add(PathStep(target, y, math.max(from.y, y), flies ? PathMotion.fly : PathMotion.swim, swimming: !flies));
            continue;
          }
          if (!flies) continue;
          // A flyer may also settle on a slab or a path inside the block.
          final Rest rest = _rest(end.x, end.z, y, climb: withinBlock, drop: 0);
          if (rest.kind != RestKind.ground || _layer(rest.feet) != target.y || rest.feet - y <= motionEpsilon) continue;
          final Place landing = _centre(target, rest.feet);
          if (from.place.distance(landing) <= motionSegment && _check(from.place, landing, medium) == MotionStatus.clear) {
            found.add(PathStep(target, rest.feet, math.max(from.y, rest.feet), PathMotion.fly));
          }
        }
      }
    }
    return found;
  }

  List<PathStep> _around(PathStep from) {
    final List<PathStep> found = <PathStep>[];
    for (int dx = -1; dx <= 1; dx++) {
      for (int dz = -1; dz <= 1; dz++) {
        if (dx == 0 && dz == 0 || dx != 0 && dz != 0 && !profile.diagonals) continue;
        PathStep? step = _cross(from, dx, dz, jumps: false);
        if (profile.jumpHeight > profile.stepHeight) step ??= _cross(from, dx, dz, jumps: true);
        if (climbs && !from.swimming && (dx == 0 || dz == 0)) step ??= _onto(from, dx, dz);
        if (step != null) found.add(step);
      }
    }
    if (climbs && !from.swimming) {
      final PathStep? up = _climb(from, up: true), down = _climb(from, up: false);
      if (up != null) found.add(up);
      if (down != null) found.add(down);
    }
    return found;
  }

  PathStep? _climb(PathStep from, {required bool up}) {
    final int layer = _layer(from.y);
    final int target = up
        ? layer + 1
        : (from.y - layer).abs() <= motionEpsilon
        ? layer - 1
        : layer;
    if (!_climbable((x: from.block.x, y: up ? layer : target, z: from.block.z))) return null;
    return _held(from, (x: from.block.x, y: target, z: from.block.z));
  }

  /// Off a ledge onto a ladder or vine beside the body.
  PathStep? _onto(PathStep from, int dx, int dz) {
    final BlockAt column = (x: from.block.x + dx, y: _layer(from.y), z: from.block.z + dz);
    return _climbable(column) ? _held(from, column) : null;
  }

  PathStep? _held(PathStep from, BlockAt to) => _passes(from.place, climbLegs(from.place, _centre(to, to.y.toDouble())))
      ? PathStep(to, to.y.toDouble(), math.max(from.y, to.y.toDouble()), PathMotion.climb)
      : null;

  bool _passes(Place from, List<WalkLeg> legs) {
    Place at = from;
    for (final WalkLeg leg in legs) {
      if (_check(at, leg.target, leg.medium, support: leg.support) != MotionStatus.clear) return false;
      at = leg.target;
    }
    return true;
  }

  /// Follows the surface from one column to the next in quarter blocks.
  PathStep? _cross(PathStep from, int dx, int dz, {required bool jumps}) {
    final Place start = from.place;
    final int samples = (math.sqrt((dx * dx + dz * dz).toDouble()) / 0.25 - motionEpsilon).ceil();
    final double drop = math.max(profile.stepHeight, profile.maximumFall + 1);
    double feet = from.y, peak = from.y;
    Rest rest = Rest(RestKind.none, feet);
    for (int sample = 1; sample <= samples; sample++) {
      final double climb = jumps ? math.max(0, profile.jumpHeight - (feet - from.y)) : profile.stepHeight;
      final double x = start.x + dx * sample / samples, z = start.z + dz * sample / samples;
      rest = _rest(x, z, feet, climb: climb, drop: drop);
      // A body that already burns may pass through more of it on its way out.
      if (rest.kind == RestKind.hazard && sample < samples && _rest(start.x, start.z, from.y, climb: 0, drop: 0).kind == RestKind.hazard) {
        rest = _rest(x, z, feet, climb: climb, drop: drop, hazards: true);
      }
      if (!rest.usable) return null;
      feet = rest.feet;
      peak = math.max(peak, feet);
    }
    if (from.y - feet > profile.stepHeight + motionEpsilon && _level(from.y) - _level(feet) > profile.maximumFall) return null;
    if (jumps && peak - from.y <= profile.stepHeight + motionEpsilon) return null;
    final bool swimming = rest.kind == RestKind.swim;
    final PathMotion motion = jumps
        ? PathMotion.jump
        : peak - from.y > motionEpsilon
        ? PathMotion.step
        : from.y - feet > profile.stepHeight + motionEpsilon
        ? PathMotion.fall
        : swimming
        ? PathMotion.swim
        : PathMotion.walk;
    final BlockAt column = (x: from.block.x + dx, y: _layer(feet), z: from.block.z + dz);
    if (!_passes(start, walkLegs(start, _centre(column, feet), peak: peak, fromSwimming: from.swimming, toSwimming: swimming, profile: profile))) return null;
    return PathStep(column, feet, peak, motion, swimming: swimming);
  }

  /// The block a body stands on; a carpet belongs to the block under it.
  static int _level(double feet) => (feet + 0.5 + motionEpsilon).floor();
}
