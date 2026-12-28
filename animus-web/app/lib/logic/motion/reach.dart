/// What a player looks at and whether a press on it counts, as `Hitbox` and
/// `ViewerSession` on the server.
library;

import 'dart:math' as math;

import 'place.dart';

/// How far a player presses, and the ticks between two presses that count.
const double pressReach = 4.5;
const int pressTicks = 2;

/// A body a player may press: its box and whether it lives.
typedef PressBody = ({Place min, Place max, bool alive});

/// How far from [from] along [along] the box from [min] to [max] begins; null
/// when the ray misses it or it is farther than [reach].
double? rayDistance(Place from, Place along, Place min, Place max, double reach) {
  final double length = along.length;
  if (length == 0) return null;
  double near = 0, far = reach;
  for (final (double origin, double direction, double low, double high) in <(double, double, double, double)>[
    (from.x, along.x / length, min.x, max.x),
    (from.y, along.y / length, min.y, max.y),
    (from.z, along.z / length, min.z, max.z),
  ]) {
    if (direction == 0) {
      if (origin < low || origin > high) return null;
      continue;
    }
    final double first = (low - origin) / direction, last = (high - origin) / direction;
    near = math.max(near, math.min(first, last));
    far = math.min(far, math.max(first, last));
    if (near > far) return null;
  }
  return near;
}

/// The living one of [bodies] nearest along the ray, by its index.
int? aimedAt(Place from, Place along, List<PressBody> bodies, {double reach = pressReach}) {
  int? aimed;
  double nearest = double.infinity;
  for (final (int index, PressBody body) in bodies.indexed) {
    final double? distance = body.alive ? rayDistance(from, along, body.min, body.max, reach) : null;
    if (distance != null && distance < nearest) {
      nearest = distance;
      aimed = index;
    }
  }
  return aimed;
}

/// Why a press does nothing.
enum PressRefusal { unknownEntity, rateLimited, invalidDirection, outOfReach, occluded }

/// What came of a press; [last] is the tick from which the next one waits.
typedef Press = ({PressRefusal? refusal, Place? at, int? last});

/// A press at [tick] on [body], [last] the tick of the one before. [clear] tells
/// whether nothing stands between the eye and the place hit.
Press press(int tick, Place from, Place along, PressBody body, {int? last, bool Function(Place at)? clear}) {
  if (!body.alive) return (refusal: PressRefusal.unknownEntity, at: null, last: last);
  if (last != null && tick - last < pressTicks) return (refusal: PressRefusal.rateLimited, at: null, last: last);
  if (along == Place.zero) return (refusal: PressRefusal.invalidDirection, at: null, last: tick);
  final double? distance = rayDistance(from, along, body.min, body.max, pressReach);
  if (distance == null) return (refusal: PressRefusal.outOfReach, at: null, last: tick);
  final Place at = from + along * (distance / along.length);
  return clear == null || clear(at) ? (refusal: null, at: at, last: tick) : (refusal: PressRefusal.occluded, at: null, last: tick);
}
