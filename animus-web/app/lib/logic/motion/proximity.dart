/// Who comes near an NPC and leaves it, as `ProximityTracker` on the server.
library;

import 'place.dart';

/// The ticks between two looks, and the most circles one player stands in.
const int nearTicks = 5, nearMost = 64;

/// Leaving takes this much more distance, so standing on the edge fires once.
const double _leaveMargin = 0.5;

/// A circle around an NPC that starts a behavior on entering or leaving it.
typedef NearCircle = ({String key, bool leaves, double radius});

/// The circles of one NPC a player stands in, and the tick of the next look.
final class Nearness {
  const Nearness({this.inside = const <String>[], this.next = 0});

  final List<String> inside;
  final int next;

  /// The state after [tick] and the keys that fire. A [hidden] NPC is not there
  /// for the player: nothing fires, and the player enters again once it shows.
  (Nearness, List<String>) step(
    int tick,
    List<NearCircle> circles, {
    required Place npc,
    required Place player,
    bool hidden = false,
    int every = nearTicks,
    int most = nearMost,
  }) {
    if (circles.isEmpty) return (const Nearness(), const <String>[]);
    if (tick < next) return (this, const <String>[]);
    final double distance = npc.distance(player);
    final List<String> fired = <String>[], stays = <String>[];
    for (final String key in inside) {
      final NearCircle? circle = circles.where((NearCircle each) => each.key == key).firstOrNull;
      if (circle == null || hidden) continue;
      if (distance <= circle.radius + _leaveMargin) {
        stays.add(key);
      } else if (circle.leaves) {
        fired.add(key);
      }
    }
    for (final NearCircle circle in circles) {
      if (hidden || distance > circle.radius || stays.contains(circle.key) || stays.length >= most) continue;
      stays.add(circle.key);
      if (!circle.leaves) fired.add(circle.key);
    }
    return (Nearness(inside: stays, next: tick + every), fired);
  }
}
