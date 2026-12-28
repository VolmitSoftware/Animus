import 'dart:math' as math;

import 'place.dart';

/// What the server tells the client of one body in one tick.
final class WalkStep {
  const WalkStep({this.dx = 0, this.dz = 0, required this.facing, double? head, this.swinging = false, this.carried = false}) : head = head ?? facing;

  final double dx, dz;

  /// The entity's yaw and its head's yaw.
  final double facing, head;
  final bool swinging;

  /// Riding or dead: the legs rest.
  final bool carried;
}

/// Legs and body of a walking figure as the client adds them up tick by tick
/// (`WalkAnimationState`, `LivingEntity.tickHeadTurn`, `BodyRotationControl`).
/// The server sends neither.
final class WalkState {
  const WalkState({required this.bodyYaw, double? headYaw, this.position = 0, this.speed = 0, this.earlierSpeed = 0, this.stableHead = 0, this.stableTicks = 0})
    : headYaw = headYaw ?? bodyYaw;

  /// A body standing still, facing [yaw].
  const WalkState.standing(double yaw) : this(bodyYaw: yaw, stableHead: yaw);

  final double bodyYaw, headYaw;
  final double position, speed, earlierSpeed;

  /// The head's yaw a mob last turned after, and how long it has kept it.
  final double stableHead;
  final int stableTicks;

  static const double _babyLegs = 3, _playerNeck = 50, _mobNeck = 75;

  /// The state one tick later. A mob's body turns by other rules than a
  /// player's: it waits until the head has moved 15 degrees.
  WalkState next(WalkStep step, {required bool mob}) {
    final double distance = math.sqrt(step.dx * step.dx + step.dz * step.dz);
    final double nextSpeed = step.carried ? 0 : speed + (math.min(distance * 4, 1) - speed) * .4;
    final ({double body, double head, double stableHead, int stableTicks}) turned = mob ? _mobTurn(step, distance) : _playerTurn(step, distance);
    return WalkState(
      bodyYaw: turned.body,
      headYaw: turned.head,
      position: step.carried ? 0 : position + nextSpeed,
      speed: nextSpeed,
      earlierSpeed: step.carried ? 0 : speed,
      stableHead: turned.stableHead,
      stableTicks: turned.stableTicks,
    );
  }

  /// The jump of the legs when the body is hit.
  WalkState hit() => WalkState(
    bodyYaw: bodyYaw,
    headYaw: headYaw,
    position: position,
    speed: 1.5,
    earlierSpeed: earlierSpeed,
    stableHead: stableHead,
    stableTicks: stableTicks,
  );

  /// `BodyMotion.walkPhase`, [partial] of a tick after the earlier state.
  double phase({double partial = 1, bool baby = false}) => (position - speed * (1 - partial)) * (baby ? _babyLegs : 1);

  /// `BodyMotion.walkSpeed`.
  double strength({double partial = 1}) => math.min(earlierSpeed + (speed - earlierSpeed) * partial, 1);

  ({double body, double head, double stableHead, int stableTicks}) _playerTurn(WalkStep step, double distance) {
    double target = bodyYaw;
    if (distance * distance > .0025000002) {
      final double way = math.atan2(step.dz, step.dx) * 180 / math.pi - 90;
      final double off = (wrapDegrees(step.facing) - way).abs();
      target = off > 95 && off < 265 ? way - 180 : way;
    }
    if (step.swinging) target = step.facing;
    double body = bodyYaw + wrapDegrees(target - bodyYaw) * .3;
    final double neck = wrapDegrees(step.facing - body);
    if (neck.abs() > _playerNeck) body += neck - neck.sign * _playerNeck;
    return (body: body, head: step.head, stableHead: step.head, stableTicks: 0);
  }

  ({double body, double head, double stableHead, int stableTicks}) _mobTurn(WalkStep step, double distance) {
    if (distance * distance > 2.5000003e-7) {
      final double head = _within(step.head, step.facing, _mobNeck);
      return (body: step.facing, head: head, stableHead: head, stableTicks: 0);
    }
    if ((step.head - stableHead).abs() > 15) {
      return (body: _within(bodyYaw, step.head, _mobNeck), head: step.head, stableHead: step.head, stableTicks: 0);
    }
    final int ticks = stableTicks + 1;
    final double neck = _mobNeck * (1 - ((ticks - 10) / 10).clamp(0, 1));
    return (body: ticks > 10 ? _within(bodyYaw, step.head, neck) : bodyYaw, head: step.head, stableHead: stableHead, stableTicks: ticks);
  }

  /// `Mth.rotateIfNecessary`: [yaw] brought to at most [most] degrees from [to].
  static double _within(double yaw, double to, double most) => to - wrapDegrees(to - yaw).clamp(-most, most);
}

/// What follows from the tick before, from tick 0 on. Any tick can be asked in
/// any order; every [_kept]th state is remembered so that a jump back is cheap.
final class TickTrack<S extends Object> {
  TickTrack(this.start, this.next);

  static const int _kept = 64;

  final S start;
  final S Function(S before, int tick) next;
  final List<S> _states = <S>[];
  S? _last;
  int _lastTick = 0;

  S at(int tick) {
    if (_states.isEmpty) _states.add(start);
    if (tick <= 0) return start;
    int from = math.min(tick ~/ _kept, _states.length - 1) * _kept;
    S state = _states[from ~/ _kept];
    final S? last = _last;
    if (last != null && _lastTick <= tick && _lastTick > from) (from, state) = (_lastTick, last);
    for (int at = from + 1; at <= tick; at++) {
      state = next(state, at);
      if (at % _kept == 0 && at ~/ _kept == _states.length) _states.add(state);
    }
    _last = state;
    _lastTick = tick;
    return state;
  }
}
