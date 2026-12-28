/// How a body moves between two places of rest, and along a whole way: up in
/// place, across, then down, as `Maneuver` and `PathExecution` on the server.
library;

import 'dart:math' as math;

import 'motion_check.dart';
import 'movement_profile.dart';
import 'path_planner.dart';
import 'place.dart';

/// One straight piece of a move.
final class WalkLeg {
  const WalkLeg(this.target, this.medium, {this.support = false, this.onGround = false, this.landing});

  final Place target;
  final MotionMedium medium;

  /// Whether the body needs ground at the end of every step.
  final bool support;
  final bool onGround;

  /// What the body rests in at the end, where that is checked once more.
  final MotionMedium? landing;
}

/// The pieces from [from] over the height [peak] to [to].
List<WalkLeg> walkLegs(Place from, Place to, {required double peak, required bool fromSwimming, required bool toSwimming, required MovementProfile profile}) {
  final List<WalkLeg> legs = <WalkLeg>[];
  if (profile.flies || !profile.walks) {
    _add(legs, from, WalkLeg(to, profile.flies ? MotionMedium.air : MotionMedium.water));
    return legs;
  }
  final double top = math.max(peak, math.max(from.y, to.y));
  if ((from.y - to.y).abs() <= motionEpsilon && top - from.y <= motionEpsilon && fromSwimming == toSwimming) {
    _add(legs, from, toSwimming ? WalkLeg(to, MotionMedium.water) : WalkLeg(to, MotionMedium.ground, support: true, onGround: true));
    return legs;
  }
  final MotionMedium loose = profile.swims ? MotionMedium.amphibiousAir : MotionMedium.ground, settled = toSwimming ? MotionMedium.water : MotionMedium.ground;
  final Place raised = Place(from.x, top, from.z), across = Place(to.x, top, to.z);
  final bool drops = top - to.y > motionEpsilon;
  _add(legs, from, WalkLeg(raised, loose));
  _add(legs, raised, WalkLeg(across, loose, onGround: !drops && !toSwimming, landing: drops ? null : settled));
  if (drops) _add(legs, across, WalkLeg(to, loose, onGround: !toSwimming, landing: settled));
  return legs;
}

/// A climb straight up, down or across on a ladder or vine.
List<WalkLeg> climbLegs(Place from, Place to) {
  final List<WalkLeg> legs = <WalkLeg>[];
  _add(legs, from, WalkLeg(to, MotionMedium.climb));
  return legs;
}

/// Splits what is longer than a block and a half.
void _add(List<WalkLeg> legs, Place from, WalkLeg leg) {
  final double distance = from.distance(leg.target);
  if (distance <= motionEpsilon) return;
  final int pieces = distance > 1.5 ? (distance - motionEpsilon).ceil() : 1;
  for (int piece = 1; piece < pieces; piece++) {
    legs.add(WalkLeg(from.towards(leg.target, piece / pieces), leg.medium, support: leg.support));
  }
  legs.add(leg);
}

/// Where a body is on its way: the leg it walks and the distance the last step
/// had left at a corner.
final class WalkPoint {
  const WalkPoint(this.place, {this.leg = 0, this.carry = 0, this.medium = MotionMedium.ground, this.onGround = true});

  final Place place;
  final int leg;
  final double carry;

  /// What the step that led here went through.
  final MotionMedium medium;
  final bool onGround;
}

/// The legs of a planned way from [origin] to [goal].
final class PathWalk {
  PathWalk(this.origin, List<PathStep> steps, Place goal, MovementProfile profile)
    : legs = origin == goal ? const <WalkLeg>[] : _legs(origin, steps, goal, profile);

  /// A straight way without blocks.
  PathWalk.straight(this.origin, Place goal) : legs = _straight(origin, goal);

  final Place origin;
  final List<WalkLeg> legs;

  static List<WalkLeg> _straight(Place origin, Place goal) {
    final List<WalkLeg> legs = <WalkLeg>[];
    _add(legs, origin, WalkLeg(goal, MotionMedium.ground, support: true, onGround: true));
    return legs;
  }

  static List<WalkLeg> _legs(Place origin, List<PathStep> steps, Place goal, MovementProfile profile) {
    final List<WalkLeg> legs = <WalkLeg>[];
    Place last = origin;
    bool swimming = steps.first.swimming;
    for (final PathStep step in steps) {
      final Place target = step.place;
      final double peak = step.motion == PathMotion.start ? math.max(last.y, target.y) : step.peak;
      legs.addAll(
        step.motion == PathMotion.climb
            ? climbLegs(last, target)
            : walkLegs(last, target, peak: peak, fromSwimming: swimming, toSwimming: step.swimming, profile: profile),
      );
      last = target;
      swimming = step.swimming;
    }
    final Place end = profile.flies || !profile.walks ? goal : Place(goal.x, last.y, goal.z);
    return legs..addAll(walkLegs(last, end, peak: math.max(last.y, end.y), fromSwimming: swimming, toSwimming: swimming, profile: profile));
  }

  double get length {
    double total = 0;
    Place at = origin;
    for (final WalkLeg leg in legs) {
      total += at.distance(leg.target);
      at = leg.target;
    }
    return total;
  }

  WalkPoint get start => WalkPoint(origin);
  Place get end => legs.lastOrNull?.target ?? origin;

  /// The next step from [from], at most [distance] and what the last one had
  /// left, never more than a block; null at the end.
  WalkPoint? next(WalkPoint from, double distance) {
    if (from.leg >= legs.length) return null;
    final WalkLeg leg = legs[from.leg];
    final double budget = math.min(1, distance + from.carry), left = from.place.distance(leg.target);
    final bool ends = left <= budget + 1e-9;
    return WalkPoint(
      ends ? leg.target : from.place.towards(leg.target, budget / left),
      leg: ends ? from.leg + 1 : from.leg,
      carry: ends ? math.max(0, budget - left) : 0,
      medium: leg.medium,
      onGround: leg.onGround && (leg.support || ends),
    );
  }
}
