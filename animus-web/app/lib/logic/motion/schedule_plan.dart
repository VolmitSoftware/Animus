/// Where an NPC with a schedule goes at a time of day, as `SchedulePlan` on the
/// server. Times are world ticks; a day has 24000.
library;

import 'dart:math' as math;

import '../gui/gui_json.dart';
import 'place.dart';

const int dayTicks = 24000;

/// The ticks between two looks at the clock, and the seconds until a refused way
/// is tried again.
const int scheduleStepTicks = 20, scheduleRetrySeconds = 30;

/// Blocks per second where neither schedule nor NPC names a speed.
const double scheduleSpeed = 2;

/// How high the eyes are that face a location's yaw, and how far ahead they look.
const double scheduleEyes = 1.62, scheduleFacing = 4;

/// How often a wanderer looks for a place inside its circle before it goes home.
const int _wanderDraws = 8;

bool _allows(JsonMap location, bool storm) => switch (location['weather']) {
  'clear' => !storm,
  'storm' => storm,
  _ => true,
};

int _time(JsonMap location) => asInt(location['time']) ?? 0;

/// The time in effect: the latest one at or before [time], else the last of
/// the day before. Null when the weather allows none.
int? scheduleSlot(List<JsonMap> locations, int time, {bool storm = false}) {
  final int day = time % dayTicks;
  final Iterable<int> times = locations.where((JsonMap each) => _allows(each, storm)).map(_time);
  final Iterable<int> begun = times.where((int each) => each <= day);
  return (begun.isEmpty ? times : begun).fold<int?>(null, (int? latest, int each) => latest == null || each > latest ? each : latest);
}

/// The indexes of the locations that begin at [slot] and that the weather
/// allows.
List<int> scheduleCandidates(List<JsonMap> locations, int slot, {bool storm = false}) => <int>[
  for (final (int index, JsonMap location) in locations.indexed)
    if (_time(location) == slot && _allows(location, storm)) index,
];

/// One of [candidates], which are not empty, drawn by its chance.
int schedulePick(List<JsonMap> locations, List<int> candidates, math.Random random) {
  if (candidates.length == 1) return candidates.single;
  int chance(int index) => asInt(locations[index]['chance']) ?? 100;
  int roll = random.nextInt(candidates.fold(0, (int total, int index) => total + chance(index)));
  for (final int index in candidates) {
    roll -= chance(index);
    if (roll < 0) return index;
  }
  return candidates.last;
}

int _block(JsonMap location, String axis) => asInt(location[axis]) ?? 0;

/// The middle of the block a location names.
Place scheduleGoal(JsonMap location) => Place(_block(location, 'x') + 0.5, _block(location, 'y').toDouble(), _block(location, 'z') + 0.5);

/// The next place to wander to around [location], which has a `wander`: inside
/// its circle at its height, or inside its area.
Place scheduleWander(JsonMap location, math.Random random) {
  final JsonMap wander = asMap(location['wander']);
  int between(int low, int high) => low + random.nextInt(high - low + 1);
  final List<int> area = <int>[for (final Object? edge in asList(wander['area'])) asInt(edge) ?? 0];
  if (area case [final int x1, final int y1, final int z1, final int x2, final int y2, final int z2]) {
    final int y = _block(location, 'y').clamp(math.min(y1, y2), math.max(y1, y2));
    return Place(between(math.min(x1, x2), math.max(x1, x2)) + 0.5, y.toDouble(), between(math.min(z1, z2), math.max(z1, z2)) + 0.5);
  }
  final int radius = asInt(wander['radius']) ?? 0;
  for (int draw = 0; draw < _wanderDraws; draw++) {
    final int dx = between(-radius, radius), dz = between(-radius, radius);
    if (dx * dx + dz * dz <= radius * radius) return scheduleGoal(location) + Place(dx.toDouble(), 0, dz.toDouble());
  }
  return scheduleGoal(location);
}

/// Ticks to wait for [seconds], a number or `[least, most]`; a second between two
/// places to wander to that name none.
int scheduleWait(Object? seconds, math.Random random) {
  if (seconds case [final num least, final num most]) {
    final int from = least.toInt(), to = most.toInt();
    return 20 * (from == to ? from : from + random.nextInt(to - from + 1));
  }
  return 20 * (asInt(seconds) ?? 1);
}

/// The place an eye at [from] looks at when it faces [yaw] and [pitch].
Place facingPlace(Place from, double yaw, double pitch) => from + lookAlong(yaw, pitch) * scheduleFacing;
