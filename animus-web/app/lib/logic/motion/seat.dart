/// Where a body carries another, and where the pair may go, as `SeatGeometry`
/// and `RideSteering` on the server.
library;

import 'dart:math' as math;

import 'body_terrain.dart';
import 'maneuver.dart';
import 'motion_check.dart';
import 'movement_profile.dart';
import 'place.dart';
import 'voxel.dart';

/// A seat in the space of the body that carries it: +x left, +z ahead.
final class Seat {
  const Seat(this.x, this.y, this.z, {this.attachment = 0});

  final double x, y, z;

  /// How far above its feet the body itself is held when it rides another.
  final double attachment;

  /// The feet of a passenger held [attachment] above them, on a body at
  /// [feet] facing [yaw].
  Place passenger(Place feet, double yaw, double attachment) {
    final double radians = yaw * math.pi / 180, sin = math.sin(radians), cos = math.cos(radians);
    return Place(feet.x + x * cos - z * sin, feet.y + y - attachment, feet.z + z * cos + x * sin);
  }

  /// How high body and rider are together where they move.
  double heightWith(double bodyHeight, double attachment, double riderHeight) => math.min(8, math.max(bodyHeight, y - attachment + riderHeight));
}

enum RideOutcome { moved, blocked, unknown }

/// Where a ridden body stands after a step. It is not [grounded] while it
/// flies or swims.
final class RideStep {
  const RideStep(this.outcome, this.place, {required this.grounded});

  final RideOutcome outcome;
  final Place place;
  final bool grounded;
}

const int _maximumDrop = 3;
const double _landingDrop = 0.25;

/// Steps of a ridden body over real blocks.
final class RideSteering {
  RideSteering(this.body, this.read) : _ground = BodyTerrain(width: body.width, height: body.height, swims: body.swims, read: read);

  final MovementProfile body;
  final VoxelReader read;
  final BodyTerrain _ground;

  RideStep step(Place from, Place to) => body.flies ? _fly(from, to) : _walk(from, to);

  RideStep _walk(Place from, Place to) {
    final double climb = math.max(body.stepHeight, body.jumpHeight);
    Rest rest = _ground.rest(to.x, to.z, from.y, climb: climb, drop: _maximumDrop.toDouble());
    // A body that already stands in fire may still move.
    if (rest.kind == RestKind.hazard && _ground.rest(from.x, from.z, from.y, climb: 0, drop: 0).kind == RestKind.hazard) {
      rest = _ground.rest(to.x, to.z, from.y, climb: climb, drop: _maximumDrop.toDouble(), hazards: true);
    }
    if (rest.kind == RestKind.unknown) return RideStep(RideOutcome.unknown, from, grounded: true);
    if (!rest.usable) return RideStep(RideOutcome.blocked, from, grounded: true);
    final bool swimming = rest.kind == RestKind.swim;
    if (!swimming && !body.walks) return RideStep(RideOutcome.blocked, from, grounded: false);
    final Place target = Place(to.x, rest.feet, to.z);
    return _refusal(from, target, swimming: swimming) ?? RideStep(RideOutcome.moved, target, grounded: !swimming);
  }

  RideStep _fly(Place from, Place to) {
    final MotionStatus air = checkMotion(from, to, body.width, body.height, MotionMedium.air, read);
    if (air == MotionStatus.unknown) return RideStep(RideOutcome.unknown, from, grounded: false);
    if (air == MotionStatus.clear) return RideStep(RideOutcome.moved, to, grounded: _stands(to));
    // Flying into a surface settles on it.
    final Rest rest = _ground.rest(to.x, to.z, to.y, climb: body.stepHeight, drop: _landingDrop);
    if (rest.kind == RestKind.unknown) return RideStep(RideOutcome.unknown, from, grounded: false);
    if (rest.kind != RestKind.ground) return RideStep(RideOutcome.blocked, from, grounded: _stands(from));
    final Place target = Place(to.x, rest.feet, to.z);
    return _refusal(from, target, swimming: false) ?? RideStep(RideOutcome.moved, target, grounded: true);
  }

  /// Why the body does not get from [from] to [to]; null when it does.
  RideStep? _refusal(Place from, Place to, {required bool swimming}) {
    RideStep? refusal(MotionStatus status) => switch (status) {
      MotionStatus.clear => null,
      MotionStatus.unknown => RideStep(RideOutcome.unknown, from, grounded: !swimming),
      _ => RideStep(RideOutcome.blocked, from, grounded: !swimming),
    };
    Place at = from;
    for (final WalkLeg leg in walkLegs(from, to, peak: math.max(from.y, to.y), fromSwimming: swimming, toSwimming: swimming, profile: body)) {
      final MotionMedium? landing = leg.landing;
      final RideStep? refused =
          refusal(checkMotion(at, leg.target, body.width, body.height, leg.medium, read, support: leg.support)) ??
          (landing == null
              ? null
              : refusal(checkMotion(leg.target, leg.target, body.width, body.height, landing, read, support: landing == MotionMedium.ground)));
      if (refused != null) return refused;
      at = leg.target;
    }
    return null;
  }

  bool _stands(Place at) => checkMotion(at, at, body.width, body.height, MotionMedium.amphibiousAir, read, support: true) == MotionStatus.clear;
}

/// Where a rider gets off a body [half] wide to each side: left, right, behind
/// and ahead of it, in the order they are tried.
List<Place> dismountPlaces(Place feet, double yaw, double half) {
  final double reach = half + 0.5, radians = yaw * math.pi / 180;
  final double aheadX = -math.sin(radians) * reach, aheadZ = math.cos(radians) * reach;
  return <Place>[
    Place(feet.x + aheadZ, feet.y, feet.z - aheadX),
    Place(feet.x - aheadZ, feet.y, feet.z + aheadX),
    Place(feet.x - aheadX, feet.y, feet.z - aheadZ),
    Place(feet.x + aheadX, feet.y, feet.z + aheadZ),
  ];
}

/// Whether a player gets from [feet] to [spot] without passing through
/// anything, a step above the ground.
bool dismountReaches(Place feet, Place spot, double width, double height, VoxelReader read) {
  final double lift = math.min(0.6, height / 2), y = math.max(feet.y, spot.y) + lift;
  return checkMotion(Place(feet.x, y, feet.z), Place(spot.x, y, spot.z), width, height - lift, MotionMedium.amphibiousAir, read) == MotionStatus.clear;
}
