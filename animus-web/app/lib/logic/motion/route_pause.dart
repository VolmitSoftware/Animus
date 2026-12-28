/// The `pause` of a route, as `RoutePause` on the server times it.
library;

import '../gui/gui_json.dart';

final class RoutePause {
  const RoutePause({required this.playerRange, required this.onClick, required this.ticks, required this.lockoutTicks});

  factory RoutePause.fromJson(JsonMap json) => RoutePause(
    playerRange: asDouble(json['playerRange']) ?? 0,
    onClick: json['onClick'] == true,
    ticks: asInt(json['ticks']) ?? 20,
    lockoutTicks: asInt(json['lockoutTicks']) ?? 0,
  );

  /// How often a route looks for players near it.
  static const int checkTicks = 5;

  /// How near a player stops the route; 0 for never.
  final double playerRange;
  final bool onClick;
  final int ticks, lockoutTicks;
}

/// Until when a route stands, when it may be stopped again and when it next
/// looks for players.
final class PauseClock {
  const PauseClock({this.until = -1, this.lockedUntil = -1, this.nextCheck = -1});

  final int until, lockedUntil, nextCheck;

  bool paused(int tick) => tick < until;

  /// Whether a look for players is due at [tick]; [checked] is the clock
  /// after it.
  bool checkDue(int tick) => tick >= nextCheck;
  PauseClock checked(int tick) => PauseClock(until: until, lockedUntil: lockedUntil, nextCheck: tick + RoutePause.checkTicks);

  /// The clock once somebody stopped the route at [tick]; the same clock
  /// within the lockout.
  PauseClock pause(RoutePause settings, int tick) =>
      tick < lockedUntil ? this : PauseClock(until: tick + settings.ticks, lockedUntil: tick + settings.lockoutTicks, nextCheck: nextCheck);
}
