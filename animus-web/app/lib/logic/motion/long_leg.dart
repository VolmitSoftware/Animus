/// The way to a goal of any distance: one plan where the blocks around both
/// ends are few enough, else one after the other towards it, as `LongLeg` on
/// the server.
library;

import 'dart:math' as math;

import 'maneuver.dart';
import 'motion_check.dart';
import 'movement_profile.dart';
import 'path_planner.dart';
import 'place.dart';
import 'voxel.dart';

/// Whole blocks from a corner on, as `CaptureBounds`.
typedef BlockRoom = ({int x, int y, int z, int across, int tall, int deep});

/// One plan to make, within [room].
typedef LegRequest = ({BlockRoom room, BlockAt aim, PathLimits limits});

/// What follows a plan: the last stretch, one of several, another plan from
/// the same place, the end beside a goal nobody reaches, or nothing.
enum LegNext { last, segment, retry, arrive, blocked }

const int _attempts = 12, _directAcross = 32, _directUp = 8, _widen = 4, _widenings = 2, _voxels = 8192, _tall = 18;
const double _near = 1.5, _nearUp = 2, _progress = 1, _detour = 3;
const List<double> _turns = <double>[0, 45, -45, 90, -90, 135, -135];
const PathLimits _exactly = PathLimits(), _asFar = PathLimits(partial: true);

int _round(double value) => (value + .5).floor();

final class LongLeg {
  LongLeg(Place origin, this.goal, {required this.width, required this.height, double? range})
    : range = range ?? double.infinity,
      _best = origin.distance(goal),
      _from = origin;

  final Place goal;
  final double width, height;

  /// How far one plan may reach.
  final double range;

  double _best;
  Place _from;
  int _tries = 0, _turn = 0, _side = 0, _wide = 0;
  bool _nearby = false, _asksNearby = false, _terrain = false;

  /// Plans in a row that came no closer.
  int get tries => _tries;

  /// Whether it is the terrain that blocks the way, and not how far a plan
  /// can look.
  bool get terrainBlocks => _terrain;

  /// The next plan from [at].
  LegRequest request(Place at) {
    _from = at;
    final BlockAt target = blockAt(goal);
    _asksNearby = false;
    final int wider = _turn == 0 ? _wide : 0, voxels = _voxels * math.pow(_widen, wider).toInt();
    if (_turn == 0 && _fits(at)) {
      final BlockRoom room = wider == 0 ? _exact(at) : _around(at, voxels);
      _asksNearby = _nearby;
      return (room: room, aim: target, limits: _limits(_nearby ? _asFar : _exactly, wider));
    }
    final BlockRoom room = _toward(at, _turns[_turn], voxels);
    if (_turn == 0) return (room: room, aim: target, limits: _limits(_asFar, wider));
    final double angle = math.atan2(goal.z - at.z, goal.x - at.x) + _turns[_turn] * math.pi / 180;
    final BlockAt feet = blockAt(at);
    return (room: room, aim: (x: feet.x + _round(math.cos(angle) * room.across), y: feet.y, z: feet.z + _round(math.sin(angle) * room.deep)), limits: _asFar);
  }

  static PathLimits _limits(PathLimits base, int wider) {
    if (wider == 0) return base;
    final int nodes = math.min(100000, base.visited * math.pow(_widen, wider).toInt());
    return PathLimits(visited: nodes, frontier: nodes, length: base.length, partial: base.partial);
  }

  /// What to do with a finished [plan], whose blocks were all there.
  LegNext planned(PathPlan plan) {
    final bool found = plan.status == PathStatus.found;
    if (found && _turn == 0 && !_asksNearby) return _closer(LegNext.last);
    final bool fits = _fits(_from);
    if (!found && (!plan.open || _turn == 0 && _wide == _widenings && fits)) _terrain = true;
    if (_asksNearby) {
      _nearby = false;
      if (plan.steps.isNotEmpty && _isBeside(plan.steps.last.place)) return _closer(LegNext.arrive);
    } else if (plan.status == PathStatus.unreachable && _turn == 0 && plan.steps.isEmpty && fits) {
      _nearby = true;
      _tries++;
      return LegNext.retry;
    }
    if (found || plan.status == PathStatus.partial) {
      final Place end = plan.steps.last.place;
      final double distance = end.distance(goal);
      if (distance <= _best - _progress) {
        _best = distance;
        _turn = _wide = 0;
        return _closer(LegNext.segment);
      }
      if (_turn != 0 && end.distance(_from) >= _detour) {
        if (++_tries >= _attempts) return LegNext.blocked;
        _side = _turn;
        _turn = 0;
        return LegNext.segment;
      }
    }
    if (_turn == 0 && _wide < _widenings && plan.open) {
      _wide++;
      return LegNext.retry;
    }
    if (++_tries >= _attempts) return LegNext.blocked;
    // Straight on failed: to the side of the last detour, else the next turn.
    _turn = _turn == 0 && _side != 0 ? _side : _turn % (_turns.length - 1) + 1;
    return LegNext.retry;
  }

  LegNext _closer(LegNext next) {
    _tries = 0;
    _terrain = false;
    return next;
  }

  bool _isBeside(Place end) =>
      Place(end.x, 0, end.z).flatDistance(Place(goal.x, 0, goal.z)) <= _near + motionEpsilon && (end.y - goal.y).abs() <= _nearUp + motionEpsilon;

  /// Whether one plan can hold all of the way from [at].
  bool _fits(Place at) {
    if (at.distance(goal) > range) return false;
    final Place way = goal - at;
    if (way.x.abs() > _directAcross || way.z.abs() > _directAcross || way.y.abs() > _directUp) return false;
    final BlockRoom room = _exact(at);
    return room.across * room.deep * room.tall <= _voxels;
  }

  int get _margin => math.max(0, ((width - 1) / 2).ceil()) + 2;

  BlockRoom _exact(Place at) {
    final BlockAt a = blockAt(at), b = blockAt(goal);
    return (
      x: math.min(a.x, b.x) - _margin,
      y: math.min(a.y, b.y) - 4,
      z: math.min(a.z, b.z) - _margin,
      across: (a.x - b.x).abs() + 2 * _margin + 1,
      tall: (a.y - b.y).abs() + 4 + height.ceil() + 3 + 1,
      deep: (a.z - b.z).abs() + 2 * _margin + 1,
    );
  }

  /// A room of [voxels] that holds the feet near one side and reaches towards
  /// the goal, turned by [turn] degrees.
  BlockRoom _toward(Place at, double turn, int voxels) {
    final BlockAt feet = blockAt(at);
    final int body = height.ceil(), tall = math.max(_tall, body + 12);
    int side = math.sqrt(voxels / tall).floor();
    if (range < side) side = math.max(2 * _margin + 3, range.floor() + 1);
    final int half = (side - 1) ~/ 2, reach = math.max(0, half - _margin - 1);
    int x = feet.x, z = feet.z;
    final Place way = goal - at;
    if (Place(way.x, 0, way.z).length > .5 || turn != 0) {
      final double angle = math.atan2(way.z, way.x) + turn * math.pi / 180;
      x += _round(math.cos(angle) * reach);
      z += _round(math.sin(angle) * reach);
    }
    final int below = way.y > 2
        ? 4
        : way.y < -2
        ? tall - body - 4
        : (tall - body - 4) ~/ 2;
    return (x: x - half, y: feet.y - below, z: z - half, across: side, tall: tall, deep: side);
  }

  /// [_exact] grown on every side to [voxels].
  BlockRoom _around(Place at, int voxels) {
    final BlockRoom exact = _exact(at);
    int side = math.sqrt(voxels / exact.tall).floor();
    if (range < side) side = math.max(math.max(exact.across, exact.deep), range.floor() * 2 + 1);
    int across = math.max(exact.across, side), deep = math.max(exact.deep, side);
    while (across * deep * exact.tall > voxels) {
      if (across > exact.across && across - exact.across >= deep - exact.deep) {
        across--;
      } else {
        deep--;
      }
    }
    return (x: exact.x - (across - exact.across) ~/ 2, y: exact.y, z: exact.z - (deep - exact.deep) ~/ 2, across: across, tall: exact.tall, deep: deep);
  }
}

/// The blocks of [room] alone.
final class _RoomField implements VoxelField {
  _RoomField(this.world, this.room);

  final VoxelWorld world;
  final BlockRoom room;

  @override
  Voxel? at(int x, int y, int z) => contains(x, y, z) ? world.at(x, y, z) : null;

  @override
  bool contains(int x, int y, int z) =>
      x >= room.x && y >= room.y && z >= room.z && x < room.x + room.across && y < room.y + room.tall && z < room.z + room.deep;

  @override
  late final bool complete = world.loaded(_chunk(room.x), _chunk(room.z), _chunk(room.x + room.across - 1), _chunk(room.z + room.deep - 1));

  static int _chunk(int block) => (block / 16).floor();
}

/// How a leg ended: at its goal, beside it, not at all, or where the blocks
/// that are known end.
enum LegEnd { goal, beside, blocked, unknown }

/// The walks of a leg, one after the other.
typedef WalkedLeg = ({List<PathWalk> walks, LegEnd end});

/// One plan of a leg and what came of it.
typedef LegPlan = ({LegRequest request, PathPlan plan, LegNext? next});

/// Walks from [from] to [goal] through [world]. [seen] gets every plan.
WalkedLeg walkLeg(
  VoxelWorld world,
  Place from,
  Place goal,
  MovementProfile profile, {
  double? range,
  int most = 60,
  void Function(LegPlan plan, LongLeg leg, Place at)? seen,
}) {
  final LongLeg leg = LongLeg(from, goal, width: profile.width, height: profile.height, range: range);
  final List<PathWalk> walks = <PathWalk>[];
  Place at = from;
  for (int plans = 0; plans < most; plans++) {
    final LegRequest request = leg.request(at);
    final PathPlan plan = planPath(_RoomField(world, request.room), blockAt(at), request.aim, profile, limits: request.limits);
    final LegNext? next = plan.status == PathStatus.unavailableTerrain ? null : leg.planned(plan);
    if (next == LegNext.last || next == LegNext.segment || next == LegNext.arrive) {
      final PathWalk walk = PathWalk(at, plan.steps, next == LegNext.last ? goal : plan.steps.last.place, profile);
      walks.add(walk);
      at = walk.end;
    }
    seen?.call((request: request, plan: plan, next: next), leg, at);
    switch (next) {
      case null:
        return (walks: walks, end: LegEnd.unknown);
      case LegNext.last:
        return (walks: walks, end: LegEnd.goal);
      case LegNext.arrive:
        return (walks: walks, end: LegEnd.beside);
      case LegNext.blocked:
        return (walks: walks, end: LegEnd.blocked);
      case LegNext.segment || LegNext.retry:
        break;
    }
  }
  return (walks: walks, end: LegEnd.blocked);
}
