import 'dart:math' as math;

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/route_model.dart';
import '../../logic/npc/route_usage.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/map/map_camera.dart';
import '../../parts/map/route_terrain.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import 'route_walk.dart';

/// What a press on the map does.
enum RouteTool { select, point, guide }

/// A place in a route: `points` or `guides`, and the index there.
typedef RouteSpot = (String, int);

/// The one who walks a route: where they stand, and what counts where the
/// route sets nothing.
typedef RouteWalker = ({String? world, (double, double, double)? origin, String? name, String? style, double? speed});

/// Who walks [route], which stands in an NPC, a trait group or a file of its
/// own. The first NPC that uses a file lends it its world.
RouteWalker walkerOf(FileContext route) {
  final Editor editor = route.editor;
  switch (route.kind) {
    case DocumentKind.npc:
      final RouteUserPlace place = routeUserPlace(route.document.json);
      final JsonMap movement = asMap(asMap(route.document.json)['movement']);
      return (world: place.world, origin: place.origin, name: editor.actions.nameOf(DocumentKind.npc, route.id), style: asString(movement['style']), speed: asDouble(movement['speed']));
    case DocumentKind.route:
      final AnimusDocument? user = routeUsers(editor.store.workspace?.documents ?? const <AnimusDocument>[], route.id).firstOrNull;
      if (user == null) return _nobody;
      final RouteUserPlace place = routeUserPlace(user.json);
      return (world: place.world, origin: place.origin, name: editor.actions.nameOf(DocumentKind.npc, user.id), style: null, speed: null);
    default:
      final JsonMap movement = asMap(asMap(asMap(route.document.json)['values'])['movement']);
      return (world: null, origin: null, name: null, style: asString(movement['style']), speed: asDouble(movement['speed']));
  }
}

const RouteWalker _nobody = (world: null, origin: null, name: null, style: null, speed: null);

/// The recordings of the workspace with their lengths in ticks, when known.
Map<String, int?> recordingLengths(Editor editor) => <String, int?>{
      for (final LibraryEntry each in editor.store.library(DocumentKind.recording)) each.id: each.summary.seconds == null ? null : (each.summary.seconds! * 20).round(),
    };

/// What the map, the list and the dock of one route share, and every edit
/// that they make. It stays while the page is open.
final class RouteWork {
  RouteWork._(this._editor, {required this.keeps}) : _picked = keeps ? first : null;

  static final Expando<Map<String, RouteWork>> _kept = Expando<Map<String, RouteWork>>();

  /// The one of [route], whose `$` is where the route begins.
  static RouteWork of(FileContext route) => (_kept[route.state] ??= <String, RouteWork>{})[route.root] ??= RouteWork._(route.editor, keeps: route.kind == DocumentKind.route);

  static const RouteSpot first = ('points', 0);

  /// The dock of a route file always shows a place. In the form of an NPC the
  /// picked one opens in the list, and folds again.
  final bool keeps;

  final Editor _editor;
  final MapCamera camera = MapCamera();
  late final RouteWalk walk = RouteWalk(_editor);

  /// That of the map while one is on the page.
  RouteTerrain? terrain;

  RouteSpot? _picked;
  RouteTool? _tool;

  void _change(void Function() edit) => _editor.view.change(edit);

  /// The picked place, as long as [route] has it.
  RouteSpot? picked(JsonMap route) {
    final RouteSpot? spot = _picked;
    return spot != null && spot.$2 < asList(route[spot.$1]).length ? spot : null;
  }

  int _asked = 0;

  /// Somebody asked to see [spot]. Answers false when this [request] was
  /// followed before. Whoever draws reads the new pick right away.
  bool asked(int request, RouteSpot spot) {
    if (request == _asked) return false;
    _asked = request;
    _picked = spot;
    return true;
  }

  void pick(RouteSpot? next) {
    if (next != _picked) _change(() => _picked = next);
  }

  /// A press on the map: null for the ground, and for the picked place. The
  /// walker goes to the place.
  void press(RouteSpot? spot, RouteSpec spec) {
    if (spot != null || !keeps) pick(spot);
    if (spot != null) walk.goTo(spot.$1 == 'guides' ? spec.points.length + spot.$2 : spot.$2, _editor.window);
  }

  /// A route without a point starts with adding one.
  RouteTool tool(RouteSpec spec) {
    final RouteTool tool = _tool ?? (spec.points.isEmpty ? _tool = RouteTool.point : RouteTool.select);
    return tool == RouteTool.guide && spec.order != 'random' ? RouteTool.select : tool;
  }

  void use(RouteTool next) => _change(() => _tool = next);
}

/// The edits of one route. Each builds on the newest one, so that keys held
/// down add up.
final class RouteEdits {
  RouteEdits(this.file) : work = RouteWork.of(file);

  final FileContext file;
  final RouteWork work;

  JsonMap get route => asMap(file.latest.at(r'$'));
  RouteWalker get walker => walkerOf(file.latest);

  void write(JsonMap next, String step, {String? coalesce}) => file.latest.edit(r'$', next, step: step, coalesce: coalesce);

  static RouteNode? _last(List<RouteEntry> entries) => entries.whereType<RouteNode>().lastOrNull;

  /// Why nothing more can be added, or null.
  static String? full(RouteSpec spec, {bool guide = false}) => guide
      ? (spec.guides.length >= routeMaxGuides ? 'At most $routeMaxGuides guides' : null)
      : switch (spec.order == 'wander' ? routeMaxWanderCentres : routeMaxPoints) {
          final int most when spec.points.length >= most => 'At most $most points',
          _ => null,
        };

  /// A new place that somebody pressed on the map. Its height is that of the
  /// one before, or of the ground when that is known.
  RouteSpot? addAt(double x, double z, {required bool guide}) {
    final RouteSpec spec = RouteSpec(route);
    if (full(spec, guide: guide) case final String because) {
      file.editor.toasts.say(because);
      return null;
    }
    final double near = _last(guide ? spec.guides : spec.points)?.y ?? _last(spec.points)?.y ?? (walker.origin?.$2 ?? 64).floorToDouble();
    return _add(spec, x, work.terrain?.snap(x, z, near)?.toDouble() ?? near, z, guide: guide);
  }

  RouteSpot _add(RouteSpec spec, double x, double y, double z, {required bool guide}) {
    final RouteSpot made = (guide ? 'guides' : 'points', (guide ? spec.guides : spec.points).length);
    write(addRouteNode(route, x, y, z, guide: guide), guide ? 'add guide' : 'add point');
    work.pick(made);
    return made;
  }

  /// Two blocks east of the last one, else of the NPC.
  (double, double, double) end({bool guide = false}) {
    final RouteSpec spec = RouteSpec(route);
    final RouteNode? last = _last(guide ? spec.guides : spec.points) ?? _last(spec.points);
    final (double, double, double)? origin = walker.origin;
    final double x = (last?.x ?? origin?.$1.floorToDouble() ?? 0) + 2;
    final double z = last?.z ?? origin?.$3.floorToDouble() ?? 0;
    final double near = last?.y ?? origin?.$2.floorToDouble() ?? 64;
    return (x, work.terrain?.snap(x, z, near)?.toDouble() ?? near, z);
  }

  void addAtEnd({bool guide = false}) {
    final RouteSpec spec = RouteSpec(route);
    if (full(spec, guide: guide) != null) return;
    final (double x, double y, double z) = end(guide: guide);
    _add(spec, x, y, z, guide: guide);
  }

  void addStep() {
    final RouteSpec spec = RouteSpec(route);
    if (full(spec) != null) return;
    write(addRouteStep(route, recordingLengths(file.editor).keys.firstOrNull ?? ''), 'add recording step');
    work.pick(('points', spec.points.length));
  }

  /// Puts a place down, on the ground when that is known.
  void put(RouteSpot spot, double x, double z) {
    final RouteTerrain? terrain = work.terrain;
    write(terrain == null ? moveRouteNode(route, spot.$1, spot.$2, x, z) : terrain.placed(route, spot.$1, spot.$2, x, z), 'move ${spotName(RouteSpec(route), spot).toLowerCase()}');
    work.pick(spot);
  }

  void nudge(RouteSpot spot, double dx, double dz) {
    write(nudgeRouteNode(route, spot.$1, spot.$2, dx, dz), 'move ${spotName(RouteSpec(route), spot).toLowerCase()}', coalesce: '\$.${spot.$1}[${spot.$2}]');
    work.pick(spot);
  }

  /// Takes a place away and answers with the one that follows it, if any.
  RouteSpot? remove(RouteSpot spot) {
    final JsonMap before = route;
    final String name = spotName(RouteSpec(before), spot);
    final int left = asList(before[spot.$1]).length - 1;
    final RouteSpot? picked = work.picked(before);
    write(removeRouteNode(before, spot.$1, spot.$2), 'remove ${name.toLowerCase()}');
    final RouteSpot? next = left > 0 ? (spot.$1, math.min(spot.$2, left - 1)) : null;
    if (picked != null && picked.$1 == spot.$1 && picked.$2 >= spot.$2) work.pick(picked == spot ? next : (picked.$1, picked.$2 - 1));
    return next;
  }

  void move(int from, int to) {
    write(reorderRoutePoint(route, from, to), 'move point');
    work.pick(('points', to));
  }

  /// In order is what a route without an order does.
  void order(String order) => write(order == 'sequence' ? (setRouteOrder(route, order)..remove('order')) : setRouteOrder(route, order), 'change order');
}

/// "Point 3", "Step 4" for one that plays a recording, "Guide 12". Guides
/// count on from the points, as the map numbers them.
String spotName(RouteSpec spec, RouteSpot spot) => switch (spot) {
      ('guides', final int index) => 'Guide ${spec.points.length + index + 1}',
      (_, final int index) => '${index < spec.points.length && spec.points[index] is RouteStep ? 'Step' : 'Point'} ${index + 1}',
    };
