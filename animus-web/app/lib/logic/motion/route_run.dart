/// The way an NPC takes along a route, tick by tick, as `RouteNavigator` leads
/// it: it waits, walks to the next point through the blocks that are there,
/// and goes on by the rules of the route.
library;

import 'dart:math' as math;

import '../../mc/npc/npc_look.dart' show NpcPose;
import '../gui/gui_json.dart';
import '../npc/route_model.dart';
import '../recording/recording_model.dart';
import '../recording/recording_play.dart';
import 'body_motion.dart';
import 'body_terrain.dart';
import 'long_leg.dart';
import 'maneuver.dart';
import 'motion_check.dart';
import 'movement.dart';
import 'movement_profile.dart';
import 'place.dart';
import 'route_order.dart';
import 'voxel.dart';
import 'walk_state.dart';

/// What goes on from one tick to another.
enum StretchKind { waits, walks, plays }

final class RouteStretch {
  const RouteStretch(this.kind, {required this.from, required this.to, this.arrival = -1, this.recording});

  final StretchKind kind;
  final int from, to;

  /// The point it leads to; -1 for a pause.
  final int arrival;
  final String? recording;
}

/// A way that nobody finds, and what the NPC did about it.
final class BlockedLeg {
  const BlockedLeg({required this.tick, required this.from, required this.to, required this.arrival, this.missing, this.jumped = false});

  final int tick;
  final Place from, to;
  final int arrival;

  /// The recording a step names in vain.
  final String? missing;

  /// Whether the NPC was moved to its goal.
  final bool jumped;
}

/// Where the walker is at one tick.
final class _Beat {
  const _Beat(this.place, this.look, {this.yaw, this.pitch = 0, this.jumps = false, this.show, this.played = 0});

  final Place place;
  final GaitLook look;

  /// Where the server turns it to; null for where it was.
  final double? yaw;
  final double pitch;

  /// It got here without a way.
  final bool jumps;
  final RecordingShow? show;
  final int played;

  _Beat seen(GaitLook look) => _Beat(place, look, yaw: yaw, pitch: pitch, jumps: jumps, show: show, played: played);
}

/// The body as a client adds it up. It turns to [yaw] within [left] ticks.
final class _Body {
  const _Body(this.walk, {required this.yaw, required this.seen, this.left = 0});

  _Body.standing(double yaw) : this(WalkState.standing(yaw), yaw: yaw, seen: yaw);

  final WalkState walk;
  final double yaw, seen;
  final int left;

  /// A client turns a body in so many ticks (`lerpHeadRotationStep`).
  static const int _steps = 3;

  _Body next(_Beat from, _Beat to, {required bool mob}) {
    final double goal = to.yaw ?? yaw;
    int left = goal == yaw ? this.left : _steps;
    double seen = this.seen;
    if (to.jumps) (seen, left) = (goal, 0);
    if (left > 0) seen += wrapDegrees(goal - seen) / left--;
    final Place way = to.jumps || identical(from, to) ? Place.zero : to.place - from.place;
    final WalkStep step = WalkStep(dx: way.x, dz: way.z, facing: seen, swinging: to.show?.swingAt(to.played.toDouble()) != null);
    return _Body(
      walk.next(step, mob: mob),
      yaw: goal,
      seen: seen,
      left: left,
    );
  }
}

final class RouteRun {
  /// [route] walked by [npc] from [from] on. Its body is [width] and [height]
  /// large. Without [land] every way is straight. A [reusable] route has its
  /// own speed even when it names none.
  RouteRun(
    JsonMap route, {
    JsonMap npc = const <String, Object?>{},
    required Place from,
    double yaw = 0,
    double width = 0.6,
    double height = 1.8,
    bool reusable = true,
    this.land,
    this.recording,
    int seed = 1,
  }) : order = RouteOrder(route, home: from),
       movement = MovementSettings.of(npc),
       type = asString(npc['type']) ?? 'minecraft:player',
       _declared = NpcPose.parse(npc['pose']) ?? NpcPose.standing,
       _mode = PathMode.values.asNameMap()[route['mode']] ?? PathMode.walk,
       _width = math.min(_widest, width),
       _height = math.min(_tallest, height),
       _random = math.Random(seed) {
    _speed = movement.routeSpeed(reusable || route['speed'] is num ? order.speed : null);
    _look = (pose: _declared, gait: Gait.plain);
    _yaw = _first = yaw;
    _beats.add(_Beat(from, _look));
    if (order.points.isNotEmpty || order.order == 'wander') _state = order.start(_state, from, _random);
  }

  final RouteOrder order;
  final MovementSettings movement;
  final String type;
  final VoxelWorld? land;
  final Recording? Function(String id)? recording;

  /// `RouteRules.hullWidth` and `hullHeight`: larger bodies hang over.
  static const double _widest = 4, _tallest = 8;

  /// A plan that failed is made again after this many ticks.
  static const int _replan = 10;

  /// How often the walk to a recording may aim further ahead.
  static const int _skips = 5;

  /// A round of more ticks than these is not looked for.
  static const int longest = 72000;

  final NpcPose _declared;
  final PathMode _mode;
  final double _width, _height;
  final math.Random _random;
  late final double _speed;

  final List<_Beat> _beats = <_Beat>[];
  final List<RouteStretch> stretches = <RouteStretch>[];
  final List<BlockedLeg> blocked = <BlockedLeg>[];

  /// The ticks at which it is at a point or guide.
  final List<({int tick, int arrival})> arrivals = <({int tick, int arrival})>[];

  RouteState _state = const RouteState();
  late GaitLook _look;
  double _yaw = 0, _first = 0;
  bool _water = false, _away = false;

  Place get _place => _beats.last.place;
  int get _now => _beats.length - 1;

  bool get _player => type == 'minecraft:player';

  // How it goes on.

  /// The tick from which on a round is the same as the one before.
  int? _back;
  final Map<Object, int> _stood = <Object, int>{};

  /// Whether nothing on its way is up to chance, so that a round repeats.
  late final bool repeats = !order.retries && order.jitter == 0 && order.points.every((RouteStop each) => (each.jitter ?? 0) == 0 && each.next.length < 2);

  /// Whether another seed can give another run.
  late final bool rolls = !repeats || order.randomStart || order.wait.ranged || order.points.any((RouteStop each) => each.wait?.ranged ?? false);

  /// It ended, stopped before its end, or repeats from [back] on.
  bool get over => _back != null || _state.leg == null;
  int? get back => _back;
  bool get halted => _back == null && _state.leg == null && !_state.complete && _beats.length > 1;

  /// The last tick; null while more is to come.
  int? get length => over ? _now : null;

  /// How far it is known.
  int get known => _now;

  /// Goes on up to tick [until], or until [tired].
  void plan({required int until, bool Function()? tired}) {
    while (!over && _now < until && !(tired?.call() ?? false)) {
      _next();
    }
  }

  void _next() {
    final RouteState state = _state;
    final RouteLeg leg = state.leg!;
    final int wait = math.max(1, leg.wait);
    _stand(wait, arrival: leg.arrival);
    if (leg.pause) {
      _state = order.resume(state, _place, _random)!;
    } else if (leg.step case final RouteStep step) {
      _play(state, step);
    } else {
      _walk(state, wait);
    }
  }

  void _stand(int ticks, {int arrival = -1}) {
    stretches.add(RouteStretch(StretchKind.waits, from: _now, to: _now + ticks, arrival: arrival));
    final _Beat stands = _Beat(_place, _look, pitch: _beats.last.pitch);
    for (int tick = 0; tick < ticks; tick++) {
      _beats.add(stands);
    }
  }

  StyledLeg _styled(int arrival) {
    final MovementStyle? style = order.styleTo(arrival);
    return StyledLeg(movement, MovementProfile.onRoute(type, _width, _height, movement.legMode(_mode, style)), type, style: style);
  }

  void _walk(RouteState state, int wait) {
    final RouteLeg leg = state.leg!;
    final StyledLeg styled = _styled(leg.arrival);
    final Place from = _place;
    // Without blocks nobody knows how high the ground is.
    final Place goal = land == null && order.order == 'wander' ? Place(leg.goal!.x, from.y, leg.goal!.z) : leg.goal!;
    final double speed = state.speed ?? _speed;
    final PathMode mode = movement.legMode(_mode, order.styleTo(leg.arrival));
    // The server counts the wait as time without progress, too.
    bool there = !movement.stuck(wait) && speed >= minimumSpeed && speed <= maximumSpeed && (mode != PathMode.walk || goal.y == goal.y.roundToDouble());
    if (there) {
      there = _go(
        goal,
        styled.profile,
        idle: wait,
        arrival: leg.arrival,
        reach: () => styled.reach(speed, inWater: _water),
        look: (WalkPoint at) {
          return styled.moved(_declared, medium: at.medium, onGround: at.onGround, low: styled.crawls && _low(at.place));
        },
      );
    }
    if (there) return _arrive(state, styled);
    final RouteState? exact = order.exact(state);
    final bool jumps = exact == null && movement.teleportsWhenStuck;
    if (exact == null) blocked.add(BlockedLeg(tick: _now, from: from, to: goal, arrival: leg.arrival, jumped: jumps));
    if (jumps) {
      _jump(mode == PathMode.fly ? goal : _stuckTarget(goal, swims: mode == PathMode.swim));
      _arrive(state, styled);
    } else {
      _state = exact ?? order.failed(state);
    }
  }

  /// Walks to [goal]; false when no way leads there or it takes too long.
  bool _go(
    Place goal,
    MovementProfile profile, {
    required int idle,
    required int arrival,
    required double Function() reach,
    required GaitLook Function(WalkPoint at) look,
  }) {
    final VoxelWorld? land = _away ? null : this.land;
    List<PathWalk> walks = const <PathWalk>[];
    LegEnd end = LegEnd.unknown;
    int still = 0;
    if (land != null) {
      (:walks, :end) = walkLeg(
        land,
        _place,
        goal,
        profile,
        range: movement.pathRange,
        seen: (LegPlan plan, LongLeg _, Place _) {
          if (plan.next == LegNext.retry) still += _replan;
        },
      );
    }
    final bool stuck = movement.stuck(idle + still) && end != LegEnd.unknown;
    if (still > 0 && end != LegEnd.unknown) _stand(stuck ? movement.stuckTicks! + 1 - idle : still, arrival: arrival);
    if (stuck) return false;
    final int began = _now;
    for (final PathWalk walk in end == LegEnd.unknown ? <PathWalk>[PathWalk.straight(_place, goal)] : walks) {
      for (WalkPoint? at = walk.next(walk.start, reach()); at != null; at = walk.next(at, reach())) {
        final Place way = at.place - _place;
        if (way.x * way.x + way.z * way.z > 1e-12) _yaw = math.atan2(-way.x, way.z) * 180 / math.pi;
        _water = at.medium == MotionMedium.water;
        _look = look(at);
        _beats.add(_Beat(at.place, _look, yaw: _yaw));
        if (movement.arrived(at.place, goal)) {
          stretches.add(RouteStretch(StretchKind.walks, from: began, to: _now, arrival: arrival));
          return true;
        }
      }
    }
    if (_now > began) stretches.add(RouteStretch(StretchKind.walks, from: began, to: _now, arrival: arrival));
    return end != LegEnd.blocked;
  }

  bool _low(Place at) {
    final VoxelWorld? land = _away ? null : this.land;
    return land != null && checkMotion(at, at, _width, _height, MotionMedium.amphibiousAir, land.at) == MotionStatus.blocked;
  }

  Place _stuckTarget(Place goal, {required bool swims}) => switch (land) {
    final VoxelWorld land when !_away => BodyTerrain(width: _width, height: _height, swims: swims, read: land.at).stuckTarget(goal),
    _ => goal,
  };

  /// Is at [to] without a way there, in the tick that has been.
  void _jump(Place to, {double? yaw, double pitch = 0}) {
    _yaw = yaw ?? _yaw;
    _beats.last = _Beat(to, _look, yaw: yaw ?? _beats.last.yaw, pitch: pitch, jumps: true);
  }

  void _arrive(RouteState state, StyledLeg? styled) {
    final RouteLeg leg = state.leg!;
    arrivals.add((tick: _now, arrival: leg.arrival));
    if (leg.step == null && leg.arrival < order.points.length) {
      if (order.points[leg.arrival].teleport case <String, Object?>{'x': final num x, 'y': final num y, 'z': final num z} && final JsonMap to) {
        _jump(Place(x.toDouble(), y.toDouble(), z.toDouble()), yaw: asDouble(to['yaw']), pitch: asDouble(to['pitch']) ?? 0);
        _away = _away || to['world'] is String;
      }
    }
    _state = order.arrived(state, _place, _random);
    final bool low = (styled?.crawls ?? false) && _low(_place);
    _look = styled == null
        ? (pose: _declared, gait: Gait.plain)
        : _state.leg == null
        ? styled.finished(_declared, low: low)
        : styled.resting(_declared, inWater: _water, low: low);
    _beats.last = _beats.last.seen(_look);
    if (!repeats || _state.leg == null) return;
    final Object here = (leg.arrival, _state.direction, _state.speed, _place, _away);
    _back = _stood[here];
    _stood[here] ??= _now;
  }

  void _play(RouteState state, RouteStep step) {
    final Recording? found = recording?.call(step.recording);
    final int to = math.min(step.toTick ?? found?.durationTicks ?? 0, found?.durationTicks ?? 0);
    int from = step.fromTick;
    final Place start = _place;
    bool there = found != null && from < to;
    if (there) {
      _look = (pose: _declared, gait: Gait.plain);
      final MovementProfile profile = movement.apply(MovementProfile.onRoute(type, _width, _height, PathMode.walk), type, movement.style);
      final double reach = (movement.speed ?? recordingWalkSpeed) / 20;
      there = false;
      for (int skip = 0; !there && skip <= _skips; skip++) {
        from = math.min(to, step.fromTick + skip * recordingCatchUpTicks);
        final RecordingPose pose = found.poseAt(from);
        final Place first = Place(pose.x, pose.y, pose.z), goal = Place(first.x, (first.y + 0.000001).floorToDouble(), first.z);
        there =
            _place.distance(first) <= recordingArrived ||
            _go(goal, profile, idle: 0, arrival: state.leg!.arrival, reach: () => reach, look: (WalkPoint _) => _look);
        if (from == to) break;
      }
      if (!there && movement.teleportsWhenStuck) {
        final RecordingPose pose = found.poseAt(from);
        _jump(_stuckTarget(Place(pose.x, pose.y, pose.z), swims: false), yaw: pose.yaw, pitch: pose.pitch);
        there = true;
      }
    }
    if (!there) {
      final RecordingPose? pose = found?.poseAt(from);
      blocked.add(
        BlockedLeg(
          tick: _now,
          from: start,
          to: pose == null ? start : Place(pose.x, pose.y, pose.z),
          arrival: state.leg!.arrival,
          missing: found == null ? step.recording : null,
        ),
      );
      _state = order.failed(state);
      return;
    }
    if (from < to) {
      final RecordingShow show = RecordingShow(found!, mode: RecordingMode.once, start: from, end: to);
      stretches.add(RouteStretch(StretchKind.plays, from: _now, to: _now + show.length, arrival: state.leg!.arrival, recording: step.recording));
      for (int tick = 1; tick <= show.length; tick++) {
        final RecordingPose pose = show.at(tick).pose;
        final ({NpcPose pose, bool sneaking, bool sprinting, bool gliding}) seen = recordingLook(pose.flags, _declared, player: _player);
        final GaitLook look = (pose: seen.pose, gait: recordingGait(seen));
        _beats.add(_Beat(Place(pose.x, pose.y, pose.z), look, yaw: _yaw = pose.yaw, pitch: pose.pitch, show: show, played: tick));
      }
    }
    _water = false;
    _arrive(state, null);
  }

  // What is seen of it. Ticks go on past the end of a round.

  /// When somebody stopped it, and for how long. Later ones count the ticks of
  /// those before.
  final List<({int at, int ticks})> _holds = <({int at, int ticks})>[];

  void hold(int at, int ticks) {
    _holds.add((at: at, ticks: ticks));
    _track = null;
  }

  void release() {
    if (_holds.isEmpty) return;
    _holds.clear();
    _track = null;
  }

  /// Whether it stands still because somebody stopped it.
  bool heldAt(double tick) => _holds.any((({int at, int ticks}) each) => tick > each.at && tick <= each.at + each.ticks);

  /// The tick of the round, without the holds.
  int _index(int tick) {
    int at = tick;
    for (final ({int at, int ticks}) each in _holds) {
      if (tick > each.at) at -= math.min(tick - each.at, each.ticks);
    }
    if (_back case final int back when at > _now) return back + 1 + (at - back - 1) % (_now - back);
    return at.clamp(0, _now);
  }

  _Beat _beat(int tick) => _beats[_index(tick)];

  /// The points it arrives at in [tick], in any round.
  Iterable<int> arrivedAt(int tick) sync* {
    if (tick > _now && _back == null) return;
    final int at = _index(tick);
    for (int index = arrivals.length - 1; index >= 0 && arrivals[index].tick >= at; index--) {
      if (arrivals[index].tick == at) yield arrivals[index].arrival;
    }
  }

  TickTrack<_Body>? _track;
  bool _mob = true;

  TickTrack<_Body> _bodies({required bool mob}) {
    if (_track case final TickTrack<_Body> track when mob == _mob) return track;
    _mob = mob;
    return _track = TickTrack<_Body>(_Body.standing(_first), (_Body before, int tick) => before.next(_beat(tick - 1), _beat(tick), mob: mob));
  }

  Place placeAt(double tick) {
    final int whole = tick.floor();
    final _Beat a = _beat(whole), b = _beat(whole + 1);
    return b.jumps ? a.place : a.place.towards(b.place, tick - whole);
  }

  /// The body at [tick], in the places of the world. A [mob] turns by other
  /// rules than a player.
  BodyMotion at(double tick, {required bool mob, bool baby = false}) {
    final int whole = tick.floor();
    final double part = tick - whole;
    final _Beat a = _beat(whole), b = _beat(whole + 1);
    final TickTrack<_Body> bodies = _bodies(mob: mob);
    final WalkState was = bodies.at(whole).walk, next = bodies.at(whole + 1).walk;
    double turned(double from, double to) => b.jumps ? from : from + wrapDegrees(to - from) * part;
    return BodyMotion(
      place: placeAt(tick),
      bodyYaw: turned(was.bodyYaw, next.bodyYaw),
      headYaw: turned(was.headYaw, next.headYaw),
      headPitch: turned(a.pitch, b.pitch),
      walkPhase: next.phase(partial: part, baby: baby),
      walkSpeed: next.strength(partial: part),
      pose: a.look.pose,
      gait: a.look.gait,
      swing: a.show?.swingAt(a.played + (identical(b.show, a.show) ? part : 0)),
    );
  }

  GaitLook lookAt(double tick) => _beat(tick.floor()).look;

  /// The slots a recording it plays has changed, with their item.
  Map<String, JsonMap?> wornAt(double tick) {
    final _Beat beat = _beat(tick.floor());
    return beat.show?.at(beat.played).equipment ?? const <String, JsonMap?>{};
  }

  /// What it does at [tick]; null once it has ended.
  RouteStretch? stretchAt(double tick) {
    final int at = _index(tick.floor());
    int low = 0, high = stretches.length;
    while (low < high) {
      final int middle = (low + high) ~/ 2;
      stretches[middle].to > at ? high = middle : low = middle + 1;
    }
    return low < stretches.length ? stretches[low] : null;
  }

  /// Its places from tick [from] to [to], without those on a straight line
  /// between two others.
  List<Place> wayOf(int from, int to) {
    final List<Place> way = <Place>[_beats[from].place];
    for (int tick = from + 1; tick <= to; tick++) {
      final Place next = _beats[tick].place;
      if (next == way.last) continue;
      if (way.length > 1 && _straight(way[way.length - 2], way.last, next)) way.removeLast();
      way.add(next);
    }
    return way;
  }

  static bool _straight(Place a, Place b, Place c) {
    final Place one = b - a, two = c - b;
    final double along = one.x * two.x + one.y * two.y + one.z * two.z;
    return along > 0 && one.length * two.length - along < 1e-6;
  }

  /// The tick after [tick] from which on it goes to point [arrival], or the
  /// first one when nothing later leads there.
  int? wayTo(int arrival, {int tick = 0}) {
    int? first;
    for (final RouteStretch each in stretches) {
      if (each.kind == StretchKind.waits || each.arrival != arrival) continue;
      first ??= each.from;
      if (each.from >= tick) return each.from;
    }
    return first;
  }
}
