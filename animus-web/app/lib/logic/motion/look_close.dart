/// Whom an NPC looks at and how it turns, as `LookClose` on the server
/// decides it. Its settings are the module `animus:look-close`.
library;

import 'dart:math' as math;

import '../gui/gui_json.dart';
import 'place.dart';

const String lookCloseModule = 'animus:look-close';

/// A yaw and pitch in Minecraft degrees.
typedef Facing = ({double yaw, double pitch});

/// Someone an NPC could look at; [viewing] when they already see it.
typedef LookCandidate<P> = ({P who, Place eye, bool viewing});

/// The most a look turns in one tick, in degrees.
typedef TurnRate = ({double yaw, double pitch});

/// The facing from [eye] toward [target]; null when they are the same place.
Facing? facingFrom(Place eye, Place target) {
  final Place away = target - eye;
  if (away.length < 0.000001) return null;
  return (yaw: _degrees(math.atan2(-away.x, away.z)), pitch: -_degrees(math.atan2(away.y, math.sqrt(away.x * away.x + away.z * away.z))));
}

double _degrees(double radians) => radians * 180 / math.pi;

/// The eye of a body [height] blocks high that stands at [feet].
Place eyeOf(Place feet, double height) => Place(feet.x, feet.y + height * 0.8, feet.z);

/// The facing after [ticks] ticks of turning from [from] toward [target], at
/// most [rate] a tick; at once without a rate.
Facing turnToward(Facing from, Facing target, {TurnRate? rate, int ticks = 1}) {
  if (rate == null) return target;
  final double yaw = wrapDegrees(target.yaw - from.yaw), pitch = target.pitch - from.pitch;
  return (
    yaw: yaw.abs() <= rate.yaw * ticks ? target.yaw : from.yaw + yaw.sign * rate.yaw * ticks,
    pitch: pitch.abs() <= rate.pitch * ticks ? target.pitch : from.pitch + pitch.sign * rate.pitch * ticks,
  );
}

/// Where an NPC with nobody to look at turns every [delayTicks].
final class RandomLook {
  const RandomLook({this.active = true, this.delayTicks = 60, this.yaw = (0, 360), this.pitch = (0, 0)});

  final bool active;
  final int delayTicks;
  final (double, double) yaw, pitch;

  Facing pick(math.Random random) {
    double between((double, double) range) => range.$1 == range.$2 ? range.$1 : range.$1 + random.nextDouble() * (range.$2 - range.$1);
    final double turned = between(yaw);
    return (yaw: turned, pitch: between(pitch));
  }
}

final class LookClose {
  const LookClose({
    this.range = 10,
    this.lineOfSight = false,
    this.whileNavigating = false,
    this.npcs = false,
    this.randomLook,
    this.headOnly = false,
    this.perPlayer = false,
    this.permissions = const <String>[],
    this.turnRate,
    this.switchTicks = 0,
  });

  /// How often an NPC looks again, and how many it checks its line of sight to.
  static const int intervalTicks = 5, sightChecks = 3;
  static const int _maximumDelay = 12000;

  final double range;
  final bool lineOfSight, whileNavigating, npcs, headOnly, perPlayer;
  final RandomLook? randomLook;
  final List<String> permissions;
  final TurnRate? turnRate;

  /// How long one is looked at before a random other; 0 always takes the best.
  final int switchTicks;

  /// The module's settings; null without the module, when it is off, or when
  /// the server refuses it.
  static LookClose? of(JsonMap definition) {
    final Object? module = asMap(definition['modules'])[lookCloseModule];
    if (module is! JsonMap || module['enabled'] == false) return null;
    final double range = asDouble(module['range']) ?? 10;
    final int? switchTicks = _ticks(module, 'switchTicks', 0);
    final RandomLook? random = _random(module['randomLook']);
    if (range < 1 || range > 64 || module.containsKey('range') && module['range'] is! num || switchTicks == null) return null;
    if (module.containsKey('randomLook') && random == null) return null;
    final JsonMap? rate = module['turnRate'] is JsonMap ? asMap(module['turnRate']) : null;
    return LookClose(
      range: range,
      lineOfSight: module['lineOfSight'] == true,
      whileNavigating: module['whileNavigating'] == true,
      npcs: module['npcs'] == true,
      randomLook: random,
      headOnly: module['headOnly'] == true,
      perPlayer: module['perPlayer'] == true,
      permissions: jsonStrings(module['permissions']),
      turnRate: rate == null ? null : (yaw: asDouble(rate['yaw']) ?? 40, pitch: asDouble(rate['pitch']) ?? 10),
      switchTicks: switchTicks,
    );
  }

  static RandomLook? _random(Object? json) {
    if (json is! JsonMap) return null;
    final int? delay = _ticks(json, 'delayTicks', 60);
    (double, double) range(String key, (double, double) fallback) => switch (json[key]) {
      [final num from, final num to] => (from.toDouble(), to.toDouble()),
      _ => fallback,
    };
    final (double, double) yaw = range('yaw', (0, 360)), pitch = range('pitch', (0, 0));
    if (delay == null || yaw.$1 > yaw.$2 || pitch.$1 > pitch.$2) return null;
    return RandomLook(active: json['enabled'] != false, delayTicks: delay, yaw: yaw, pitch: pitch);
  }

  static int? _ticks(JsonMap json, String key, int fallback) {
    if (!json.containsKey(key)) return fallback;
    final int? ticks = asInt(json[key]);
    return ticks == null || ticks < 1 || ticks > _maximumDelay ? null : ticks;
  }

  /// Those in range, best first: who sees the NPC before others, then the
  /// nearer; at most [sightChecks].
  List<LookCandidate<P>> ranked<P>(Place eye, Iterable<LookCandidate<P>> candidates) {
    final List<(int, double, LookCandidate<P>)> near = <(int, double, LookCandidate<P>)>[];
    for (final LookCandidate<P> candidate in candidates) {
      final double distance = candidate.eye.distance(eye);
      if (distance <= range) near.add((near.length, distance, candidate));
    }
    near.sort(((int, double, LookCandidate<P>) a, (int, double, LookCandidate<P>) b) {
      if (a.$3.viewing != b.$3.viewing) return a.$3.viewing ? -1 : 1;
      final int nearer = a.$2.compareTo(b.$2);
      return nearer != 0 ? nearer : a.$1.compareTo(b.$1);
    });
    return <LookCandidate<P>>[for (final (int, double, LookCandidate<P>) entry in near.take(sightChecks)) entry.$3];
  }

  /// Whom to look at among [ranked]: with [switchTicks] the [current] one
  /// while it stays, and a random one each time [due]; otherwise the best.
  P? choose<P>(List<P> ranked, {P? current, bool due = false, required math.Random random}) {
    if (ranked.isEmpty) return null;
    if (switchTicks == 0) return ranked.first;
    if (due) return ranked[random.nextInt(ranked.length)];
    return ranked.contains(current) ? current : ranked.first;
  }

  /// What a body with its eye at [eye] looks at: the [viewer], the eye of a
  /// player, before the nearest of the [others]; null with nobody in range.
  Place? watched(Place eye, {Place? viewer, Iterable<Place> others = const <Place>[]}) {
    if (viewer != null && viewer.distance(eye) <= range) return viewer;
    if (!npcs) return null;
    Place? nearest;
    double best = range;
    for (final Place other in others) {
      final double away = other.distance(eye);
      if (away <= best) (nearest, best) = (other, away);
    }
    return nearest;
  }

  bool admits(bool Function(String permission) permitted) => permissions.every(permitted);
}
