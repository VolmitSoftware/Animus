import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' hide StageFrame;

import '../../frame/editor_scope.dart' hide Place;
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/route_run.dart' show BlockedLeg;
import '../../logic/npc/route_model.dart';
import '../../logic/terrain/terrain_path.dart' show terrainRoutePath;
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/route_lines.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_follow.dart';
import '../../parts/stage/stage_pictures.dart';
import '../../parts/stage/stage_terrain.dart';
import 'route_walk.dart';
import 'route_work.dart';

/// The colours of the marks, from the page.
typedef RouteColours = ({int accent, int problem});

/// A route on a stage: its points on the ground, the ways between them, and
/// the one who walks there.
final class RouteScene {
  /// [landed] runs when other blocks have come.
  RouteScene(this._editor, this.walk, {required void Function() landed}) {
    terrain = StageTerrain(_editor.models, landed);
    stage.moment = _moment;
    walk.playback.addListener(stage.touch);
    _editor.skins.addListener(stage.touch);
  }

  final Editor _editor;
  final RouteWalk walk;
  late final StagePictures _pictures = StagePictures(_editor, stage.touch);
  late final StageController stage = StageController(models: _editor.models, pictures: (String id) => _pictures.of(id));
  late final StageFollow view = StageFollow(stage);
  late final StageTerrain terrain;

  JsonMap _route = const <String, Object?>{};
  RouteSpec _spec = RouteSpec(const <String, Object?>{});
  RouteWalker? _walker;
  int? _picked;
  RouteColours _colours = (accent: routePointColour, problem: routePointColour);
  Vector3 _origin = Vector3.zero;
  Object? _drawn, _numbered;

  /// The route as it is drawn, with a point that is held where it is now.
  RouteSpec _shown = RouteSpec(const <String, Object?>{});

  /// A point under the pointer, on its way.
  ({RouteSpot spot, double x, double z, double offX, double offY})? _drag;

  void dispose() {
    walk.playback.removeListener(stage.touch);
    _editor.skins.removeListener(stage.touch);
    terrain.dispose();
  }

  /// Every place of the route and where its walker begins, on the stage.
  List<Vector3> get _places => <Vector3>[
    if (_walker?.origin case (final double x, final double y, final double z)) Vector3(x, y, z) - _origin,
    for (final RouteNode node in _spec.placed) ...<Vector3>[
      Vector3(node.x, node.y, node.z) - _origin,
      if (_spec.order == 'wander' && !node.guide)
        for (final int side in const <int>[-1, 1]) Vector3(node.x + side * _spec.wanderRadius, node.y, node.z + side * _spec.wanderRadius) - _origin,
    ],
    if (_walker?.origin == null && _spec.placed.isEmpty) Vector3.zero,
  ];

  /// Shows [route] with the point [picked] and the one who walks it.
  void show(JsonMap route, RouteWalker walker, {int? picked, required RouteColours colours}) {
    _route = route;
    _spec = RouteSpec(route);
    _walker = walker;
    _picked = picked;
    _colours = colours;
    final List<RouteNode> placed = _spec.placed;
    final (double x, double y, double z) =
        walker.origin ??
        switch (placed.firstOrNull) {
          final RouteNode node => (node.x, node.y, node.z),
          null => (0, 0, 0),
        };
    // Without land the ground lies under the lowest point.
    final double low = placed.fold(y, (double low, RouteNode node) => math.min(low, node.y));
    _origin = Vector3(x.floorToDouble(), low.floorToDouble(), z.floorToDouble());
    terrain.show(walker.world, _origin, path: terrainRoutePath(_spec, home: walker.origin));
    stage.land = terrain.ground;
    _lines();
    view.show(_places, vectorOf(walk.run.placeAt(walk.playback.run)) - _origin, land: terrain.bounds);
    stage.touch();
  }

  /// The points and ways stay as they are while somebody walks on them.
  void _lines() {
    final ({RouteSpot spot, double x, double z, double offX, double offY})? drag = _drag;
    final Object now = (_route, _picked, _colours, _origin, walk.revision, drag == null ? null : (drag.x, drag.z));
    if (now == _drawn) return;
    _drawn = now;
    final RouteSpec spec = _shown = drag == null ? _spec : RouteSpec(moveRouteNode(_route, drag.spot.$1, drag.spot.$2, drag.x, drag.z));
    final List<List<Place>>? ways = drag == null ? walk.ways : null;
    List<Vector3> on(Iterable<Place> way) => <Vector3>[for (final Place each in way) vectorOf(each) - _origin];
    stage
      ..stand('route', routeLines(spec, _origin, links: ways == null, numbers: false, picked: _picked, accent: _colours.accent))
      ..stand('ways', routeWays('ways', <List<Vector3>>[for (final List<Place> each in ways ?? const <List<Place>>[]) on(each)]))
      ..stand(
        'blocked',
        routeWays(
          'blocked',
          <List<Vector3>>[
            if (drag == null)
              for (final BlockedLeg each in walk.blocked) on(<Place>[each.from, each.to]),
          ],
          colour: _colours.problem,
          width: 3,
          dashed: true,
        ),
      );
  }

  void _numbers() {
    final Eye eye = stage.camera.eye;
    final Object now = (_drawn, eye, stage.widthPx, stage.heightPx);
    if (now == _numbered || stage.heightPx <= 0) return;
    _numbered = now;
    stage.stand('numbers', readableNumbers(_shown, _origin, eye: eye, high: stage.heightPx, locate: stage.locate, picked: _picked));
  }

  bool _moment(double ticks) {
    if (_walker == null) return false;
    _lines();
    _numbers();
    if (!walk.goes) {
      stage.stand('npc', const <StageThing>[]);
      return false;
    }
    final BodyMotion motion = walk.motion;
    final double tick = walk.playback.run;
    final NpcPicture picture = walk.body.at(tick, motion, origin: _origin, models: stage.figures, time: ticks, items: walk.run.wornAt(tick));
    stage.stand('npc', picture.things, undrawn: picture.undrawn);
    view.go(vectorOf(motion.place) - _origin, ticks);
    return walk.playback.playing;
  }

  // What is under the pointer.

  /// Pixels around a point that count as on it.
  static const double _around = 16;

  bool onWalker(StagePoint point) {
    final StageHit? hit = stage.pick(point.x, point.y);
    return hit != null && (hit.key == 'npc' || hit.key.startsWith('npc/'));
  }

  /// The point or guide next to [point].
  RouteSpot? spotAt(StagePoint point) {
    RouteSpot? found;
    double best = _around;
    for (final (String key, List<RouteEntry> entries) in <(String, List<RouteEntry>)>[('points', _spec.points), ('guides', _spec.guides)]) {
      for (final (int index, RouteEntry entry) in entries.indexed) {
        if (entry is! RouteNode) continue;
        final ScreenPoint? at = stage.locate(_placeOf(entry));
        if (at == null) continue;
        final double away = math.sqrt((at.x - point.x) * (at.x - point.x) + (at.y - point.y) * (at.y - point.y));
        if (away < best) (found, best) = ((key, index), away);
      }
    }
    return found;
  }

  Vector3 _placeOf(RouteNode node) => Vector3(node.x, node.y, node.z) - _origin;

  RouteNode? _nodeAt(RouteSpot spot) => _spec.positionOf(spot.$1 == 'guides' ? _spec.points.length + spot.$2 : spot.$2);

  /// Takes hold of [spot] at [point].
  void grab(RouteSpot spot, StagePoint point) {
    final RouteNode? node = _nodeAt(spot);
    final ScreenPoint? at = node == null ? null : stage.locate(_placeOf(node));
    if (at != null) _drag = (spot: spot, x: node!.x, z: node.z, offX: at.x - point.x, offY: at.y - point.y);
  }

  /// Moves what is held over the ground at its height.
  void drag(StagePoint point) {
    final ({RouteSpot spot, double x, double z, double offX, double offY})? held = _drag;
    final RouteNode? node = held == null ? null : _nodeAt(held.spot);
    if (held == null || node == null) return;
    final Ray3 ray = stage.camera.eye.rayThrough(point.x + held.offX, point.y + held.offY, stage.widthPx, stage.heightPx);
    final double high = node.y - _origin.y, distance = (high - ray.origin.y) / ray.direction.y;
    if (!distance.isFinite || distance <= 0 || distance > _farthest) return;
    final Vector3 to = ray.at(distance) + _origin;
    _drag = (spot: held.spot, x: snapBlock(to.x), z: snapBlock(to.z), offX: held.offX, offY: held.offY);
    stage.touch();
  }

  static const double _farthest = 512;

  /// Lets go, and answers where it lies now when that is another place.
  (RouteSpot, double, double)? drop({bool keeps = true}) {
    final ({RouteSpot spot, double x, double z, double offX, double offY})? held = _drag;
    final RouteNode? node = held == null ? null : _nodeAt(held.spot);
    _drag = null;
    stage.touch();
    return !keeps || held == null || node == null || (node.x == held.x && node.z == held.z) ? null : (held.spot, held.x, held.z);
  }
}
