/// Where a body looks from tick to tick: whom the server turns it to
/// (`LookTurns`), and how the client moves head and body after that.
library;

import 'dart:math' as math;

import '../motion/look_close.dart';
import '../motion/place.dart';
import '../motion/walk_state.dart';

/// Yaws are absolute; the pitch is that of the head.
typedef Turned = ({double body, double head, double pitch});

final class Gaze {
  Gaze({int seed = 1}) : _random = math.Random(seed);

  /// The client goes to a new facing in this many ticks (`lerpHeadRotationStep`).
  static const int _steps = 3;

  /// After a pause no more ticks than these are made up for.
  static const int _most = 200;

  final math.Random _random;
  Facing? _home;
  int _tick = 0, _nextRandom = 0, _left = 0;

  // On the server.
  double _yaw = 0, _head = 0, _pitch = 0;

  // On the client.
  double _seenYaw = 0, _seenHead = 0, _seenPitch = 0, _oldPitch = 0;
  WalkState _old = const WalkState.standing(0), _now = const WalkState.standing(0);

  void _reset(Facing home, int tick) {
    _home = home;
    _tick = tick;
    _nextRandom = tick;
    _left = 0;
    _yaw = _head = _seenYaw = _seenHead = home.yaw;
    _pitch = _seenPitch = _oldPitch = home.pitch;
    _old = _now = WalkState.standing(home.yaw);
  }

  /// How the body stands at [ticks]. [home] is what its file says, [viewer]
  /// the eye of somebody near, [others] those of the other NPCs. The head goes
  /// at most [most] degrees from [home].
  Turned at(double ticks, {required Facing home, required LookClose? look, required bool mob, required Place eye, Place? viewer, Iterable<Place> others = const <Place>[], double? most}) {
    final int tick = ticks.floor();
    if (look == null) {
      _reset(home, tick);
      return (body: home.yaw, head: home.yaw, pitch: home.pitch);
    }
    if (_home != home || tick < _tick) _reset(home, _home == null ? 0 : tick);
    if (tick - _tick > _most) _tick = tick - _most;
    while (_tick < tick) {
      _tick++;
      if (_tick % LookClose.intervalTicks == 0) _look(home, look, eye, viewer, others, most);
      _follow(mob);
    }
    final double part = ticks - tick;
    double between(double from, double to) => from + wrapDegrees(to - from) * part;
    return (body: between(_old.bodyYaw, _now.bodyYaw), head: between(_old.headYaw, _now.headYaw), pitch: _oldPitch + (_seenPitch - _oldPitch) * part);
  }

  void _look(Facing home, LookClose look, Place eye, Place? viewer, Iterable<Place> others, double? most) {
    final Place? watched = look.watched(eye, viewer: viewer, others: others);
    Facing? target = watched == null ? null : facingFrom(eye, watched);
    final RandomLook? random = look.randomLook;
    if (target == null && random != null && random.active && _tick >= _nextRandom) {
      target = random.pick(_random);
      _nextRandom = _tick + random.delayTicks;
    }
    if (target == null) return;
    if (most != null) target = (yaw: home.yaw + wrapDegrees(target.yaw - home.yaw).clamp(-most, most), pitch: target.pitch.clamp(-most, most));
    final Facing next = turnToward((yaw: look.headOnly ? _head : _yaw, pitch: _pitch), target, rate: look.turnRate, ticks: LookClose.intervalTicks);
    _head = next.yaw;
    _pitch = next.pitch;
    if (!look.headOnly) _yaw = next.yaw;
    _left = _steps;
  }

  void _follow(bool mob) {
    _oldPitch = _seenPitch;
    if (_left > 0) {
      _seenYaw += wrapDegrees(_yaw - _seenYaw) / _left;
      _seenHead += wrapDegrees(_head - _seenHead) / _left;
      _seenPitch += (_pitch - _seenPitch) / _left;
      _left--;
    }
    _old = _now;
    _now = _now.next(WalkStep(facing: _seenYaw, head: _seenHead), mob: mob);
  }
}
