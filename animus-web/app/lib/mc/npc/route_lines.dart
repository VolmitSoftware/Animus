/// A route on the ground: a flat ring at each point with its number, a line
/// along each link that may be walked, and the area of a wanderer.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/npc/route_model.dart';

/// Points on the route, and guides.
const int routePointColour = 0xFF7BC62E, routeGuideColour = 0xFF6FB7E9;

/// A way that is done, or that a trim takes away.
int paleWay(int colour) => colour & 0xFFFFFF | 0x50000000;

const int _linkColour = 0xC0FFFFFF;

const double _ring = 0.3, _lift = 0.05, _numberBlocks = 32;

/// The things of [spec] under [key]; [origin] is the place in the world where
/// the stage has its zero. The node numbered [picked] is drawn in [accent].
/// Without [links] only the points and the area stand there.
List<StageThing> routeLines(
  RouteSpec spec,
  Vector3 origin, {
  String key = 'route',
  bool links = true,
  bool numbers = true,
  int? picked,
  int accent = _linkColour,
}) {
  Vector3 at(RouteNode node) => _onGround(node, origin);
  final List<RouteEntry> nodes = spec.nodes;
  final List<StageThing> out = <StageThing>[];
  void rings(String name, int colour, double width, bool Function(int number, RouteNode node) has) {
    final List<Vector3> ends = <Vector3>[
      for (final (int number, RouteEntry node) in nodes.indexed)
        if (node is RouteNode && has(number, node)) ..._circle(at(node)),
    ];
    if (ends.isNotEmpty) out.add(StageLines('$key/$name', ends: StageLines.endsOf(ends), colour: colour, width: width));
  }

  rings('points', routePointColour, 3, (int number, RouteNode node) => !node.guide && number != picked);
  rings('guides', routeGuideColour, 1.5, (int number, RouteNode node) => node.guide && number != picked);
  rings('picked', accent, 4, (int number, RouteNode _) => number == picked);
  if (links) {
    final List<Vector3> ends = <Vector3>[
      for (final (int a, int b) in spec.links) ...<Vector3>[at(spec.positionOf(a)!), at(spec.positionOf(b)!)],
    ];
    if (ends.isNotEmpty) out.add(StageLines('$key/links', ends: StageLines.endsOf(ends), colour: _linkColour));
  }
  if (spec.order == 'wander') {
    final List<Vector3> ends = <Vector3>[for (final RouteNode node in spec.points.whereType<RouteNode>()) ..._square(at(node), spec.wanderRadius.toDouble())];
    if (ends.isNotEmpty) out.add(StageLines('$key/area', ends: StageLines.endsOf(ends), colour: routeGuideColour));
  }
  if (numbers) {
    out.addAll(<StageThing>[
      for (final (int index, RouteEntry node) in nodes.indexed)
        if (node is RouteNode) routeNumber(key, index, at(node), range: _numberBlocks),
    ]);
  }
  return out;
}

Vector3 _onGround(RouteNode node, Vector3 origin) => Vector3(node.x, node.y + _lift, node.z) - origin;

/// The number of the node at [index] over its [place] on the stage.
WorldText routeNumber(String key, int index, Vector3 place, {double scale = 1, double? range}) => WorldText(
  '$key/$index',
  place: place + const Vector3(0, 0.15, 0),
  rows: <List<TextRun>>[
    <TextRun>[TextRun('${index + 1}')],
  ],
  billboard: Billboard.center,
  transform: Matrix4.scale(scale, scale, scale),
  pressable: false,
  range: range,
);

/// The numbers of [spec] for an [eye] before a picture [high] pixels high:
/// readable from wherever it looks, and none on another. The [picked] one
/// comes first.
List<StageThing> readableNumbers(
  RouteSpec spec,
  Vector3 origin, {
  required Eye eye,
  required double high,
  required ScreenPoint? Function(Vector3 place) locate,
  int? picked,
}) {
  final List<RouteEntry> nodes = spec.nodes;
  final List<ScreenPoint> taken = <ScreenPoint>[];
  final List<StageThing> out = <StageThing>[];
  for (final int index in <int>[
    ?picked,
    for (int at = 0; at < nodes.length; at++)
      if (at != picked) at,
  ]) {
    final RouteEntry? node = nodes.elementAtOrNull(index);
    if (node is! RouteNode) continue;
    final Vector3 place = _onGround(node, origin);
    final ScreenPoint? point = locate(place);
    if (point == null || taken.any((ScreenPoint each) => (each.x - point.x).abs() < _apart && (each.y - point.y).abs() < _apart)) continue;
    taken.add(point);
    final double pixels = 8 * fontPixel / eye.tallAt(place.distanceTo(eye.place)) * high;
    out.add(routeNumber('numbers', index, place, scale: math.max(1, _readable / pixels)));
  }
  return out;
}

/// Pixels that a number is high at least, and between two of them.
const double _readable = 12, _apart = 14;

/// The ways of a walker, each through its places on the stage.
List<StageThing> routeWays(String key, Iterable<List<Vector3>> ways, {int colour = _linkColour, double width = 2, bool dashed = false}) {
  final List<Vector3> ends = <Vector3>[
    for (final List<Vector3> way in ways)
      for (int at = 1; at < way.length; at++) ...(dashed ? _dashes(way[at - 1], way[at]) : <Vector3>[way[at - 1], way[at]]),
  ];
  const Vector3 lift = Vector3(0, _lift, 0);
  return <StageThing>[
    if (ends.isNotEmpty) StageLines(key, ends: StageLines.endsOf(<Vector3>[for (final Vector3 each in ends) each + lift]), colour: colour, width: width),
  ];
}

const double _dash = 0.5;
const int _mostDashes = 200;

Iterable<Vector3> _dashes(Vector3 from, Vector3 to) sync* {
  final Vector3 way = to - from;
  final int count = (way.length / _dash / 2).ceil().clamp(1, _mostDashes);
  for (int at = 0; at < count; at++) {
    yield from + way * (at / count);
    yield from + way * ((at + 0.6) / count);
  }
}

/// A small ring on the ground around each of [places].
List<StageThing> groundRings(String key, Iterable<Vector3> places, {required int colour, double radius = 0.12, double width = 2}) {
  final List<Vector3> ends = <Vector3>[for (final Vector3 each in places) ..._circle(each + const Vector3(0, _lift, 0), radius)];
  return <StageThing>[if (ends.isNotEmpty) StageLines(key, ends: StageLines.endsOf(ends), colour: colour, width: width)];
}

Iterable<Vector3> _circle(Vector3 centre, [double radius = _ring]) sync* {
  const int sides = 24;
  Vector3 corner(int i) => centre + Vector3(math.cos(i * 2 * math.pi / sides) * radius, 0, math.sin(i * 2 * math.pi / sides) * radius);
  for (int i = 0; i < sides; i++) {
    yield corner(i);
    yield corner(i + 1);
  }
}

Iterable<Vector3> _square(Vector3 centre, double half) sync* {
  const List<(int, int)> corners = <(int, int)>[(-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1)];
  for (int i = 1; i < corners.length; i++) {
    for (final (int x, int z) in <(int, int)>[corners[i - 1], corners[i]]) {
      yield centre + Vector3(x * half, 0, z * half);
    }
  }
}
