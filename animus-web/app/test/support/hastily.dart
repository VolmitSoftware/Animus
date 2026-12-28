import 'dart:async';

/// Runs [work] where every wait of a timer is over at once.
Future<void> hastily(Future<void> Function() work) => runZoned(
      work,
      zoneSpecification: ZoneSpecification(createTimer: (Zone self, ZoneDelegate parent, Zone zone, Duration _, void Function() run) => parent.createTimer(zone, Duration.zero, run)),
    );

/// Lets timers run until [there] holds.
Future<void> until(bool Function() there) async {
  for (int turn = 0; turn < 1000; turn++) {
    if (there()) return;
    await Future<void>.delayed(Duration.zero);
  }
  throw StateError('It never came');
}
