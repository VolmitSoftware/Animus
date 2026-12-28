/// Which point a route leads to next, as `WaypointProgress` on the server
/// chooses it. The state is a value, so a time line may go back to any of
/// them; random numbers come from outside.
library;

import 'dart:math' as math;

import '../gui/gui_json.dart';
import '../npc/route_model.dart';
import 'frontier.dart';
import 'movement.dart' show MovementStyle;
import 'place.dart';

/// What a route does once it has arrived at one of its points.
final class RouteStop {
  const RouteStop({
    required this.place,
    required this.step,
    required this.wait,
    required this.jitter,
    required this.weight,
    required this.next,
    required this.speed,
    required this.style,
    required this.teleport,
  });

  factory RouteStop.fromJson(JsonMap json) {
    final RouteEntry entry = RouteEntry.fromJson(json);
    return RouteStop(
      place: _place(entry),
      step: entry is RouteStep ? entry : null,
      wait: entry.waitTicks,
      jitter: asInt(json['jitter']),
      weight: asInt(json['weight']) ?? 1,
      next: <(int, int)>[
        for (final Object? junction in asList(json['next']))
          if (asInt(asMap(junction)['to']) case final int to) (to, asInt(asMap(junction)['weight']) ?? 1),
      ],
      speed: asDouble(json['speed']),
      style: MovementStyle.named(json['style']),
      teleport: asMap(json['teleport']),
    );
  }

  static Place? _place(RouteEntry entry) => entry is RouteNode ? Place(entry.x, entry.y, entry.z) : null;

  /// Null for a recording step, which starts at its first frame.
  final Place? place;
  final RouteStep? step;
  final RouteWait? wait;
  final int? jitter;
  final int weight;

  /// Where a sequence goes from here instead of to the next point: the point
  /// and its weight.
  final List<(int, int)> next;

  /// The speed of the route from here on.
  final double? speed;
  final MovementStyle? style;

  /// Where an arrival moves the NPC at once: `x`, `y`, `z`, `yaw`, `pitch`,
  /// `world`; empty without one.
  final JsonMap teleport;
}

/// One stretch of a route: wait [wait] ticks, then walk to [goal]. A recording
/// step has no goal, a [pause] leads nowhere.
final class RouteLeg {
  const RouteLeg({this.goal, this.point, required this.arrival, required this.wait, this.step});
  const RouteLeg.pause(this.wait) : goal = null, point = null, arrival = -1, step = null;

  final Place? goal;

  /// The point without its jitter.
  final Place? point;

  /// The number of the point or guide, as the `waypoint` trigger reports it.
  final int arrival;
  final int wait;
  final RouteStep? step;

  bool get pause => goal == null && step == null;
  bool get jittered => goal != null && goal != point;
}

/// Where a route stands. [leg] is null when it has ended or halted.
final class RouteState {
  const RouteState({
    this.leg,
    this.complete = false,
    this.next = 0,
    this.direction = 1,
    this.node = -1,
    this.centre = 0,
    this.failures = 0,
    this.speed,
    this.hops = const <int>[],
  });

  final RouteLeg? leg;
  final bool complete;

  /// The point a sequence or pingpong is on its way to, and which way it goes.
  final int next, direction;

  /// The node a random route stands at; -1 for a free place.
  final int node;

  /// The centre a wanderer strolls around.
  final int centre;

  /// How many legs failed since the last arrival.
  final int failures;

  /// The speed the last point with one set; null for the route's own.
  final double? speed;

  /// The nodes a random route still passes.
  final List<int> hops;

  RouteState _with({RouteLeg? leg, bool? complete, int? next, int? direction, int? node, int? centre, int? failures, double? speed, List<int>? hops}) =>
      RouteState(
        leg: leg,
        complete: complete ?? this.complete,
        next: next ?? this.next,
        direction: direction ?? this.direction,
        node: node ?? this.node,
        centre: centre ?? this.centre,
        failures: failures ?? this.failures,
        speed: speed ?? this.speed,
        hops: hops ?? this.hops,
      );
}

final class RouteOrder {
  RouteOrder(JsonMap route, {this.home = Place.zero})
    : order = routeOrders.contains(route['order']) ? route['order']! as String : 'sequence',
      loop = route['loop'] == true,
      wait = RouteWait.fromJson(route['waitTicks']) ?? const RouteWait(20, 20),
      jitter = asInt(route['jitter']) ?? 0,
      speed = asDouble(route['speed']) ?? 2,
      style = MovementStyle.named(route['style']),
      randomStart = route['startOffset'] == 'random',
      linkDistance = asDouble(route['linkDistance']) ?? routeDefaultLinkDistance,
      wanderRadius = asInt(asMap(route['wander'])['radius']) ?? 25,
      wanderHeight = asInt(asMap(route['wander'])['height']) ?? 3,
      points = <RouteStop>[for (final Object? point in asList(route['points'])) RouteStop.fromJson(asMap(point))],
      guides = <Place>[
        for (final Object? guide in asList(route['guides']))
          if (RouteNode.fromJson(guide, guide: true) case final RouteNode node) Place(node.x, node.y, node.z),
      ];

  /// The pause after a failed leg of a random route and of a wanderer, and the
  /// longest it grows to.
  static const int randomRetry = 100, wanderRetry = 20, maximumRetry = 1200;

  final String order;
  final bool loop, randomStart;
  final RouteWait wait;
  final int jitter;
  final double speed, linkDistance;
  final MovementStyle? style;
  final int wanderRadius, wanderHeight;
  final List<RouteStop> points;
  final List<Place> guides;

  /// Where the NPC was placed: the centre of a wanderer without points.
  final Place home;

  /// Whether a failed leg is tried again later instead of halting the route.
  bool get retries => order == 'random' || order == 'wander';

  /// The style of the way to node [arrival]; null for the NPC's own.
  MovementStyle? styleTo(int arrival) => (arrival >= 0 && arrival < points.length ? points[arrival].style : null) ?? style;

  /// The first leg from [position].
  RouteState start(RouteState state, Place position, math.Random random) {
    if (state.complete) return state;
    final RouteState fresh = RouteState(failures: state.failures, centre: state.centre);
    final int ticks = randomStart ? random.nextInt(wait.max + 1) : _draw(wait, random);
    switch (order) {
      case 'random':
        return _choose(fresh, position, ticks, random);
      case 'wander':
        return _wander(fresh, ticks, random);
      default:
        final int first = randomStart ? random.nextInt(points.length) : 0;
        return fresh._with(next: first, leg: _toPoint(first, ticks, random));
    }
  }

  /// The leg after [state]'s has arrived at [position].
  RouteState arrived(RouteState state, Place position, math.Random random) {
    final int arrival = state.leg!.arrival;
    final double? set = arrival >= 0 && arrival < points.length ? points[arrival].speed : null;
    final RouteState at = state._with(leg: state.leg, failures: 0, speed: set);
    switch (order) {
      case 'random':
        final int node = at.hops.first;
        final List<int> hops = at.hops.sublist(1);
        if (hops.isNotEmpty) return at._with(node: node, hops: hops, leg: _hop(hops.first, 1, random));
        final int ticks = _draw(node < points.length ? _waitAfter(node) : wait, random);
        return _choose(at._with(node: node, hops: hops), position, ticks, random);
      case 'wander':
        return _wander(at, _draw(points.isEmpty ? wait : _waitAfter(at.centre), random), random);
      case 'pingpong':
        final int ticks = _draw(_waitAfter(at.next), random);
        if (points.length == 1) return at._with(complete: true);
        final int ahead = at.next + at.direction;
        final int direction = ahead < 0 || ahead >= points.length ? -at.direction : at.direction;
        return at._with(direction: direction, next: at.next + direction, leg: _toPoint(at.next + direction, ticks, random));
      default:
        final int ticks = _draw(_waitAfter(at.next), random);
        final List<(int, int)> junction = points[at.next].next;
        int next = at.next + 1;
        if (junction.isNotEmpty) {
          next = junction[_weighted(<int>[for (final (int, int) way in junction) way.$2], random)].$1;
        } else if (next == points.length) {
          if (!loop) return at._with(complete: true);
          next = 0;
        }
        return at._with(next: next, leg: _toPoint(next, ticks, random));
    }
  }

  /// The same leg to the exact point, for a jittered place nobody can reach;
  /// null for any other leg.
  RouteState? exact(RouteState state) {
    final RouteLeg? leg = state.leg;
    return leg == null || !leg.jittered
        ? null
        : state._with(
            leg: RouteLeg(goal: leg.point, point: leg.point, arrival: leg.arrival, wait: 0),
          );
  }

  /// A pause after a leg that failed; a route that does not retry halts.
  RouteState failed(RouteState state) {
    if (!retries) return state._with();
    final int grown = retryTicks * math.pow(2, math.min(state.failures, 16)).toInt();
    return state._with(node: -1, hops: const <int>[], failures: state.failures + 1, leg: RouteLeg.pause(math.min(math.max(retryTicks, maximumRetry), grown)));
  }

  /// A fresh leg once a pause has passed; null when [state] is no pause.
  RouteState? resume(RouteState state, Place position, math.Random random) => state.leg?.pause != true
      ? null
      : order == 'wander'
      ? _wander(state, 1, random)
      : _choose(state, position, 1, random);

  int get retryTicks => math.max(wait.max, order == 'wander' ? wanderRetry : randomRetry);

  RouteWait _waitAfter(int point) => points[point].wait ?? wait;

  int _draw(RouteWait wait, math.Random random) => wait.ranged ? wait.min + random.nextInt(wait.max - wait.min + 1) : wait.min;

  static int _between(int reach, math.Random random) => random.nextInt(reach * 2 + 1) - reach;

  /// The index that [weights] give a random number.
  static int _weighted(List<int> weights, math.Random random) {
    int pick = random.nextInt(weights.fold(0, (int total, int weight) => total + weight));
    for (int index = 0; index < weights.length; index++) {
      if ((pick -= weights[index]) < 0) return index;
    }
    return weights.length - 1;
  }

  RouteLeg _toPoint(int index, int ticks, math.Random random) {
    final RouteStop point = points[index];
    final Place? place = point.place;
    if (place == null) return RouteLeg(arrival: index, wait: ticks, step: point.step);
    final int radius = point.jitter ?? jitter;
    Place goal = place;
    if (radius > 0) {
      int dx, dz;
      do {
        dx = _between(radius, random);
        dz = _between(radius, random);
      } while (dx * dx + dz * dz > radius * radius);
      goal = Place(place.x + dx, place.y, place.z + dz);
    }
    return RouteLeg(goal: goal, point: place, arrival: index, wait: ticks);
  }

  RouteState _wander(RouteState state, int ticks, math.Random random) {
    final int centre = points.isEmpty ? 0 : random.nextInt(points.length);
    final Place around = points.isEmpty ? home : points[centre].place ?? home;
    final int x = around.x.floor() + _between(wanderRadius, random), z = around.z.floor() + _between(wanderRadius, random);
    final int y = around.y.floor() + _between(wanderHeight, random);
    final Place goal = Place(x + 0.5, y.toDouble(), z + 0.5);
    return state._with(
      centre: centre,
      leg: RouteLeg(goal: goal, point: goal, arrival: centre, wait: ticks),
    );
  }

  // Random routes go from node to node: the points, then the guides.

  Place? _nodePlace(int index) => index < points.length ? points[index].place : guides[index - points.length];

  RouteLeg _hop(int node, int ticks, math.Random random) =>
      node < points.length ? _toPoint(node, ticks, random) : RouteLeg(goal: _nodePlace(node), point: _nodePlace(node), arrival: node, wait: ticks);

  RouteState _choose(RouteState state, Place position, int ticks, math.Random random) {
    final int excluded = state.node >= 0 && state.node < points.length ? state.node : -1;
    final int node = excluded >= 0 && points[excluded].place == null ? -1 : state.node;
    final RouteState at = state._with(node: node, hops: const <int>[]);
    final int destination = points.length == 1
        ? 0
        : _weighted(<int>[for (int index = 0; index < points.length; index++) index == excluded ? 0 : points[index].weight], random);
    if (destination == excluded) return at._with(leg: RouteLeg.pause(retryTicks));
    final List<int> hops = points[destination].place == null ? <int>[destination] : _way(node, position, destination);
    return at._with(hops: hops, leg: _hop(hops.first, ticks, random));
  }

  late final List<List<int>> _links = _linked();

  List<List<int>> _linked() {
    final int count = points.length + guides.length;
    final List<List<int>> links = <List<int>>[for (int index = 0; index < count; index++) <int>[]];
    for (int a = 0; a < count; a++) {
      final Place? from = _nodePlace(a);
      if (from == null) continue;
      for (int b = a + 1; b < count; b++) {
        final Place? to = _nodePlace(b);
        if (to == null || from.distance(to) > linkDistance) continue;
        links[a].add(b);
        links[b].add(a);
      }
    }
    return links;
  }

  /// The nodes from [node], or from [position] when that is -1, to
  /// [destination] over links; past the last link straight on.
  List<int> _way(int node, Place position, int destination) {
    final int count = points.length + guides.length, guided = guides.isEmpty ? 0 : points.length;
    final Place goal = _nodePlace(destination)!;
    final List<double> cost = List<double>.filled(count, double.infinity);
    final List<int> previous = List<int>.filled(count, -1);
    final Set<int> closed = <int>{};
    final Frontier<(double, int)> open = Frontier<(double, int)>(((double, int) a, (double, int) b) => a.$1 < b.$1);
    if (node >= 0) {
      cost[node] = 0;
      open.add((_nodePlace(node)!.distance(goal), node));
    } else {
      for (int index = guided; index < count; index++) {
        final Place? at = _nodePlace(index);
        if (at == null || position.distance(at) > linkDistance) continue;
        cost[index] = position.distance(at);
        open.add((cost[index] + at.distance(goal), index));
      }
    }
    List<int> hops(int end) {
      final List<int> found = <int>[];
      for (int cursor = end; cursor != -1 && cursor != node; cursor = previous[cursor]) {
        found.add(cursor);
      }
      return found.reversed.toList();
    }

    while (open.isNotEmpty) {
      final int at = open.takeFirst().$2;
      if (!closed.add(at)) continue;
      if (at == destination) return hops(at);
      final Place from = _nodePlace(at)!;
      for (final int neighbour in _links[at]) {
        final double through = cost[at] + from.distance(_nodePlace(neighbour)!);
        if (closed.contains(neighbour) || through >= cost[neighbour]) continue;
        cost[neighbour] = through;
        previous[neighbour] = at;
        open.add((through + _nodePlace(neighbour)!.distance(goal), neighbour));
      }
    }
    int closest = node;
    double nearest = node >= 0 ? _nodePlace(node)!.distance(goal) : double.infinity;
    for (int index = 0; index < count; index++) {
      if (!closed.contains(index)) continue;
      final double distance = _nodePlace(index)!.distance(goal);
      if (distance < nearest) (nearest, closest) = (distance, index);
    }
    if (closest >= 0) return <int>[if (closest != node) ...hops(closest), destination];
    for (int index = guided; index < count; index++) {
      final Place? at = _nodePlace(index);
      if (at != null && (closest < 0 || position.distance(at) < nearest)) (nearest, closest) = (position.distance(at), index);
    }
    return closest == destination ? <int>[destination] : <int>[closest, destination];
  }

  /// Whether the route never ends by itself.
  bool get endless => switch (order) {
    'sequence' => loop || _trapped,
    'pingpong' => points.length > 1,
    _ => true,
  };

  /// Whether junctions can lead a sequence to where no way goes to its end.
  bool get _trapped {
    List<int> after(int index) =>
        points[index].next.isNotEmpty ? <int>[for (final (int, int) way in points[index].next) way.$1] : <int>[if (index + 1 < points.length) index + 1];
    final Set<int> finishing = <int>{if (points.last.next.isEmpty) points.length - 1};
    for (bool grew = true; grew;) {
      grew = false;
      for (int index = 0; index < points.length; index++) {
        if (!finishing.contains(index) && after(index).any(finishing.contains)) grew = finishing.add(index);
      }
    }
    final Set<int> reached = <int>{
      for (int index = 0; index < points.length; index++)
        if (randomStart || index == 0) index,
    };
    final List<int> open = reached.toList();
    while (open.isNotEmpty) {
      final int at = open.removeLast();
      if (!finishing.contains(at)) return true;
      open.addAll(after(at).where(reached.add));
    }
    return false;
  }
}
