/// What the route editor shows people: waits in seconds (the JSON keeps
/// ticks), plain labels for the route's choices and problem paths named by
/// point number from 1. Writes go through [routeWith] and the route model's
/// node setters, which change one key and keep every other one as it was.
library;

import '../words.dart';
import 'route_model.dart';

/// Server ticks in one second.
const int routeTicksPerSecond = 20;

/// [ticks] as the seconds a field shows: 20 is 1, 30 is 1.5, 1 is 0.05.
num ticksToSeconds(int ticks) {
  final double seconds = ticks / routeTicksPerSecond;
  return seconds == seconds.roundToDouble() ? seconds.toInt() : seconds;
}

/// Seconds typed in a field as the whole ticks the JSON stores.
int secondsToTicks(num seconds) => (seconds * routeTicksPerSecond).round();

/// `1 s`, `1.5 s`.
String secondsText(int ticks) => '${ticksToSeconds(ticks)} s';

/// A wait for a list line: `2 s`, or `1-3 s` for a range.
String waitText(RouteWait wait) => wait.ranged ? '${ticksToSeconds(wait.min)}-${ticksToSeconds(wait.max)} s' : secondsText(wait.min);

/// The `waitTicks` value for a wait typed in seconds: one count, or with
/// [range] `[min, max]` (an empty end takes the other's value). Null when
/// nothing is typed.
Object? waitFromSeconds(num? min, num? max, {required bool range}) {
  if (!range) return min == null ? null : secondsToTicks(min);
  final num? low = min ?? max, high = max ?? min;
  if (low == null || high == null) return null;
  return <int>[secondsToTicks(low), secondsToTicks(high)];
}

const Map<String, String> routeOrderLabels = <String, String>{
  'sequence': 'In order',
  'pingpong': backAndForth,
  'random': 'Random',
  'wander': 'Wander nearby',
};

const Map<String, String> routeModeLabels = <String, String>{'walk': 'Walking', 'swim': 'Swimming', 'fly': 'Flying'};

const Map<String, String> movementStyleLabels = <String, String>{
  'walk': 'Walk',
  'sneak': 'Sneak',
  'sprint': 'Sprint',
  'swim': 'Swim',
  'crawl': 'Crawl',
  'fly': 'Fly',
  'glide': 'Glide',
};

const Map<String, String> routeSeedLabels = <String, String>{'npc': 'Same per NPC', 'random': 'New each time'};

const Map<String, String> routeStartLabels = <String, String>{'first': 'First point', 'random': 'Random point'};

/// A route problem's message in the editor's units.
String routeProblemText(String field, String message) {
  final bool wait = field.endsWith('waitTicks');
  final String text = switch (message) {
    'min above max' when wait => 'the shortest wait is longer than the longest',
    'expected whole number' when wait => 'use steps of 0.05 seconds',
    _ when wait && message.startsWith('must be') => 'use 0 to ${ticksToSeconds(routeMaxWait)} seconds',
    _ => message,
  };
  return text.isEmpty ? text : '${capital(text)}.';
}
