/// Where an NPC stands and looks from tick to tick while a behavior acts on
/// it, as the client of the one who watches adds it up.
library;

import 'dart:math' as math;

import '../../logic/motion/body_motion.dart';
import '../../logic/motion/look_close.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/walk_state.dart';
import 'npc_theatre.dart';

/// How the body stands at a moment. The place counts from where its file has
/// it, yaws are absolute.
typedef ActorStand = ({Place place, double body, double head, double pitch, double walkPhase, double walkSpeed});

final class NpcActor {
  NpcActor(this.theatre, {int seed = 1, this.edge = near}) : _random = math.Random(seed) {
    _reset();
  }

  final NpcTheatre theatre;
  final math.Random _random;

  /// How far from its place it goes, in blocks. It stands there for as long
  /// as it is further away.
  final double edge;

  /// The [edge] on a stage of its own.
  static const double near = 4;

  /// The client goes to a new facing in this many ticks (`lerpHeadRotationStep`).
  static const int _steps = 3;

  /// After a pause no more ticks than these are made up for.
  static const int _most = 200;

  /// A longer way in one tick is a jump, not a walk.
  static const double _jump = 1.5;

  /// The ticks of the behavior and of the stage that are in, and both.
  int _script = -1, _clock = 0, _ticks = 0, _nextRandom = 0, _left = 0;

  // On the server.
  double _yaw = 0, _head = 0, _pitch = 0;

  // On the client.
  double _seenYaw = 0, _seenHead = 0, _seenPitch = 0, _oldPitch = 0;
  Place _old = Place.zero, _now = Place.zero;
  WalkState _was = const WalkState.standing(0), _is = const WalkState.standing(0);

  LookClose? _look;
  Object? _lookOf;

  void _reset() {
    final ({double yaw, double pitch}) home = _home;
    _script = -1;
    _ticks = _nextRandom = _left = 0;
    _yaw = _head = _seenYaw = _seenHead = home.yaw;
    _pitch = _seenPitch = _oldPitch = home.pitch;
    _old = _now = Place.zero;
    _was = _is = WalkState.standing(home.yaw);
  }

  ({double yaw, double pitch}) get _home => switch (theatre.definition['position']) {
    final Map<String, Object?> at => (
      yaw: at['yaw'] is num ? (at['yaw']! as num).toDouble() : 0,
      pitch: at['pitch'] is num ? (at['pitch']! as num).toDouble() : 0,
    ),
    _ => (yaw: 0, pitch: 0),
  };

  /// Where the stage shows it at [script].
  Place shownAt(double script) {
    final Place away = theatre.placeAt(script) - theatre.home;
    return away.length <= edge ? away : away * (edge / away.length);
  }

  /// The last ticks of a walk that somebody has to see; it may never end.
  static const int _longest = 400;

  /// The tick from which on its walks no longer move it on the stage. The
  /// picture is a tick behind.
  late final int settles = () {
    int last = theatre.goes ? theatre.arrives(most: _longest) : 0;
    while (last > 0 && shownAt(last.toDouble()).distance(shownAt(last - 1.0)) < 1e-6 && theatre.recordedAt(last.toDouble()) == null) {
      last--;
    }
    return last == 0 ? 0 : last + 1;
  }();

  /// How it stands at the tick [script] of the behavior. While that rests and
  /// it [idles], the [clock] of the stage goes on for its looks. [viewer] is
  /// the eye of the player who is there for it, [others] those of the NPCs
  /// around it, [tall] the height of the body.
  ActorStand at(
    double script, {
    required double clock,
    required bool idles,
    required Place? viewer,
    Iterable<Place> others = const <Place>[],
    required double tall,
    required bool mob,
  }) {
    final int tick = math.max(0, script.floor()), beat = clock.floor();
    if (tick < _script) _reset();
    final bool ran = tick > _script;
    while (_script < tick) {
      _script++;
      _step(_script, viewer, others, tall, mob: mob);
    }
    if (idles && !ran) {
      for (int left = math.min(beat - _clock, _most); left > 0; left--) {
        _step(null, viewer, others, tall, mob: mob);
      }
    }
    _clock = beat;
    final double part = idles ? clock - beat : script - tick;
    // The states lie a tick back, so that there is always one to go to.
    double between(double from, double to) => from + wrapDegrees(to - from) * part;
    return (
      place: _old.towards(_now, part),
      body: between(_was.bodyYaw, _is.bodyYaw),
      head: between(_was.headYaw, _is.headYaw),
      pitch: _oldPitch + (_seenPitch - _oldPitch) * part,
      walkPhase: _is.phase(partial: part),
      walkSpeed: _is.strength(partial: part),
    );
  }

  /// One tick more: that of the behavior, or one in which it rests.
  void _step(int? tick, Place? viewer, Iterable<Place> others, double tall, {required bool mob}) {
    _ticks++;
    final double script = (tick ?? _script).toDouble();
    final NpcAct act = theatre.at(script);
    final Place next = shownAt(script), way = next - _now;
    final bool jumps = way.length > _jump, walks = !jumps && way.x * way.x + way.z * way.z > 1e-8;
    _old = jumps ? next : _now;
    _now = next;
    if (walks) _turn(facingFrom(Place.zero, Place(way.x, 0, way.z))!);
    if (tick != null) _told(tick, viewer, tall);
    if (_ticks % LookClose.intervalTicks == 0) _lookAround(act, viewer, others, tall, walks: walks);
    _oldPitch = _seenPitch;
    if (_left > 0) {
      _seenYaw += wrapDegrees(_yaw - _seenYaw) / _left;
      _seenHead += wrapDegrees(_head - _seenHead) / _left;
      _seenPitch += (_pitch - _seenPitch) / _left;
      _left--;
    }
    _was = _is;
    _is = _is.next(
      WalkStep(dx: walks ? way.x : 0, dz: walks ? way.z : 0, facing: _seenYaw, head: _seenHead, swinging: act.swing != null),
      mob: mob,
    );
    if (act.hurt == BodyMotion.hurtTicks) _is = _is.hit();
  }

  void _turn(Facing to, {bool headOnly = false}) {
    _head = to.yaw;
    _pitch = to.pitch;
    if (!headOnly) _yaw = to.yaw;
    _left = _steps;
  }

  void _told(int tick, Place? viewer, double tall) {
    for (final TheatreTurn turn in theatre.turnsAt(tick)) {
      final Facing? to = switch (turn) {
        (player: _, at: _, facing: final Facing facing) => facing,
        (player: true, at: _, facing: _) => viewer == null ? null : facingFrom(eyeOf(_now, tall), viewer),
        (player: _, :final Place? at, facing: _) => at == null ? null : facingFrom(eyeOf(theatre.placeAt(tick.toDouble()), tall), at),
      };
      if (to != null) _turn(to);
    }
  }

  /// `LookTurns`, for the one player that is here.
  void _lookAround(NpcAct act, Place? viewer, Iterable<Place> others, double tall, {required bool walks}) {
    if (!identical(act.definition, _lookOf)) {
      _lookOf = act.definition;
      _look = act.definition['modules'] is Map ? LookClose.of(act.definition) : null;
    }
    final LookClose? look = _look;
    if (look == null || walks && !look.whileNavigating || theatre.recordedAt(_script.toDouble()) != null) return;
    final Place eye = eyeOf(_now, tall);
    final Place? watched = look.watched(eye, viewer: viewer, others: others);
    Facing? target = watched == null ? null : facingFrom(eye, watched);
    final RandomLook? random = look.randomLook;
    if (target == null && random != null && random.active && _ticks >= _nextRandom) {
      target = random.pick(_random);
      _nextRandom = _ticks + random.delayTicks;
    }
    if (target == null) return;
    _turn(
      turnToward((yaw: look.headOnly ? _head : _yaw, pitch: _pitch), target, rate: look.turnRate, ticks: LookClose.intervalTicks),
      headOnly: look.headOnly,
    );
  }
}
