import 'dart:math' as math;

/// A player who walks, in blocks per tick.
const double walkPace = 4.317 / 20;

/// What a tick keeps of the speed that the legs had (`WalkAnimationState`).
const double _keeps = .6;

/// Ticks after which legs that came to rest no longer move to be seen.
const double walkFades = 12;

/// The speed of the legs at [walkPace].
final double _full = math.min(4 * walkPace, 1);

/// `walkPhase` and `walkSpeed` at both ends of a stride, where arms and legs
/// reach the furthest.
final List<({double phase, double speed})> strideEnds = <({double phase, double speed})>[(phase: 0, speed: _full), (phase: math.pi / .6662, speed: _full)];

/// `BodyMotion.walkPhase` and `walkSpeed` of a player [tick] ticks after they
/// began to walk, who stops at [until].
({double phase, double speed}) walkInPlace(double tick, {double? until}) {
  final double walked = until == null ? tick : math.min(tick, until), rested = tick - walked;
  double summed(double ticks) => _keeps * (1 - math.pow(_keeps, ticks)) / (1 - _keeps);
  final double speed = _full * (1 - math.pow(_keeps, walked)), phase = _full * (walked - summed(walked));
  return (phase: phase + speed * summed(rested), speed: speed * math.pow(_keeps, rested));
}
