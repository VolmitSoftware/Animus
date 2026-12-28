import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../host/slots.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/route_run.dart' show BlockedLeg;
import '../../logic/npc/route_model.dart';
import '../../logic/terrain/terrain_path.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/map/map_camera.dart';
import '../../parts/map/map_field.dart' show originShapes;
import '../../parts/map/map_grid.dart';
import '../../parts/map/map_view.dart';
import '../../parts/map/route_terrain.dart';
import '../../parts/stage/playback.dart';
import '../preview/npc_subject.dart';
import 'map_walker.dart';
import 'route_walk.dart';
import 'route_work.dart';

/// The route from above, with the ground under it when that is known.
class RouteMap extends StatefulWidget {
  const RouteMap(this.file, {this.readOnly = false, this.user, super.key});

  /// `$` is where the route begins.
  final FileContext file;

  /// Only shows a route that is edited somewhere else.
  final bool readOnly;

  /// The NPC or group that walks it here, in place of the first NPC that uses
  /// the file.
  final FileContext? user;

  /// The id of the map, with the button of a place on it.
  static String idOf(FileContext file) => 'route-map-${file.kind.wireName}';
  static String spotId(FileContext file, RouteSpot spot) => mapMarkerId(idOf(file), spot);

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  late final RouteWork _work = RouteWork.of(widget.file);
  late final RouteTerrain _terrain = RouteTerrain(widget.file.editor.models, () {
    // The rows and the dock say what the ground has against a point, too.
    if (mounted) widget.file.editor.view.change(() {});
  });
  late final RouteWalk _walk = widget.readOnly ? RouteWalk(widget.file.editor) : _work.walk;
  int _drawn = -1;
  RouteBounds? _under;
  DrawnGround? _ground;

  @override
  void initState() {
    _work.terrain = _terrain;
    _walk.enter();
  }

  @override
  void dispose() {
    _walk.leave();
    if (identical(_work.terrain, _terrain)) _work.terrain = null;
    _terrain.dispose();
  }

  RouteEdits get _edits => RouteEdits(widget.file);

  void _focus(RouteSpot? spot) {
    if (spot == null) return;
    final PageWindow window = widget.file.editor.window;
    window.afterBuild(() => window.focus(RouteMap.spotId(widget.file, spot), scrolls: false));
  }

  static RouteBounds _areaOf(RouteSpec spec, (double, double, double)? origin) => RouteBounds.around(
        spec.placed,
        extra: <(double, double)>[
          if (origin != null) (origin.$1, origin.$3),
          if (spec.order == 'wander')
            for (final RouteNode point in spec.points.whereType<RouteNode>()) ...<(double, double)>[
              (point.x - spec.wanderRadius, point.z - spec.wanderRadius),
              (point.x + spec.wanderRadius, point.z + spec.wanderRadius),
            ],
        ],
      );

  /// The picture is stitched again only when a tile came or the area moved.
  DrawnGround? _groundOf(RouteBounds area) {
    final RouteBounds? under = _under;
    if (_drawn == _terrain.revision && under != null && under.minX == area.minX && under.minZ == area.minZ && under.maxX == area.maxX && under.maxZ == area.maxZ) return _ground;
    _drawn = _terrain.revision;
    _under = area;
    return _ground = groundOf(_terrain.tiles(area));
  }

  bool _key(KeyPress press, RouteSpec spec) {
    if (widget.readOnly || press.control || press.meta || press.alt) return false;
    if (press.character == 'a' || press.character == 'A') {
      _edits.addAtEnd();
      return true;
    }
    if (press.key == BoxKey.escape && _work.tool(spec) != RouteTool.select) {
      _work.use(RouteTool.select);
      return true;
    }
    return false;
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _note = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(4)), shrink: 0);

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final FileContext user = widget.user ?? file;
    return Watch<(RouteSpot?, RouteTool, RouteWalker, NpcSubject, int, bool)>(
      read: (Editor editor) {
        final JsonMap route = asMap(file.at(r'$'));
        return (_work.picked(route), _work.tool(RouteSpec(route)), walkerOf(user), _walk.walkerIn(user), _terrain.revision, _terrain.available);
      },
      also: (file.key, file.part(r'$'), widget.readOnly),
      builder: (BuildContext context, Editor editor, (RouteSpot?, RouteTool, RouteWalker, NpcSubject, int, bool) now) {
        _walk.follow(file, user: user);
        return AtTick<int>(_walk.playback, read: (Playback _) => _walk.revision, builder: (BuildContext context, int _) => _map(now.$1, now.$2, now.$3));
      },
    );
  }

  Widget _map(RouteSpot? picked, RouteTool tool, RouteWalker walker) {
    final JsonMap route = asMap(widget.file.at(r'$'));
    final RouteSpec spec = RouteSpec(route);
    final RouteBounds area = _areaOf(spec, walker.origin);
    _terrain.cover(walker.world, area, terrainRoutePath(spec, home: walker.origin));
    final Map<(String, int), List<String>> warnings = _terrain.warnings(spec);
    final Map<(int, int), (int, int, int)> steep = _terrain.steepLinks(spec);
    final bool adds = !widget.readOnly && tool != RouteTool.select;
    final String? note = _terrain.note();
    final RouteMapShapes shapes = RouteMapShapes(route, spec, walker, steep, _walk.blocked);
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      MapView(
        id: RouteMap.idOf(widget.file),
        label: 'Route map',
        camera: _camera,
        area: area,
        ground: _groundOf(area),
        picked: picked,
        markers: <MapMarker>[
          for (final (String key, List<RouteEntry> entries) in <(String, List<RouteEntry>)>[('guides', spec.guides), ('points', spec.points)])
            for (final (int index, RouteEntry entry) in entries.indexed)
              if (entry is RouteNode)
                MapMarker((key, index), spotName(spec, (key, index)), entry.x, entry.z,
                    sign: '${key == 'guides' ? spec.points.length + index + 1 : index + 1}', diamond: key == 'guides', warns: warnings.containsKey((key, index)), hint: warnings[(key, index)]?.join('. '), moves: !widget.readOnly),
        ],
        shapes: shapes.draw,
        onPicked: (Object? id) => _work.press(id as RouteSpot?, spec),
        onMoved: widget.readOnly ? null : (Object id, double x, double z) => _edits.put(id as RouteSpot, x, z),
        onPressed: adds ? (double x, double z) => _focus(_edits.addAt(x, z, guide: tool == RouteTool.guide)) : null,
        onNudged: widget.readOnly ? null : (Object id, double dx, double dz) => _edits.nudge(id as RouteSpot, dx, dz),
        onRemoved: widget.readOnly ? null : (Object id) => _focus(_edits.remove(id as RouteSpot)),
        onKey: (KeyPress press) => _key(press, spec),
        empty: spec.placed.isNotEmpty ? null : (adds ? 'Press the map to add the first point' : 'No points yet'),
        over: _walk.goes ? (MapCamera camera) => MapWalker(_walk, camera) : null,
      ),
      if (note != null) StyledBox(styles: const <BoxStyle>[_note], children: <Widget>[MutedLine(note)]),
      if (_walk.goes) PlayRow(_walk.playback, id: 'route-walk'),
    ]);
  }

  /// A map that only shows has a view of its own.
  late final MapCamera _camera = widget.readOnly ? MapCamera() : _work.camera;
}

/// The lines of a route: who goes where, and which way.
final class RouteMapShapes {
  RouteMapShapes(this.route, this.spec, this.walker, this.steep, [this.blocked = const <BlockedLeg>[]]);

  final JsonMap route;
  final RouteSpec spec;
  final RouteWalker walker;

  /// The legs that nobody can walk.
  final Map<(int, int), (int, int, int)> steep;

  /// The ways that the walker did not find.
  final List<BlockedLeg> blocked;

  WorkColors? _colors;
  List<DrawnShape> _resting = const <DrawnShape>[];

  /// While nothing moves the lines stay: a random order has very many.
  List<DrawnShape> draw(WorkColors c, MapDrag? drag) {
    if (drag != null) return _draw(c, drag);
    if (!identical(c, _colors)) {
      _colors = c;
      _resting = _draw(c, null);
    }
    return _resting;
  }

  List<DrawnShape> _draw(WorkColors c, MapDrag? drag) {
    final RouteSpec shown = switch (drag) {
      null => spec,
      _ => switch (drag.id) {
          final RouteSpot spot => RouteSpec(moveRouteNode(route, spot.$1, spot.$2, drag.x, drag.z)),
          _ => spec,
        },
    };
    final int line = c.link.value, warns = c.warning.value;
    return <DrawnShape>[
      if (shown.order == 'wander')
        for (final RouteNode each in shown.points.whereType<RouteNode>())
          DrawnRect(each.x - shown.wanderRadius, each.z - shown.wanderRadius, shown.wanderRadius * 2, shown.wanderRadius * 2, c.link.withOpacity(.5).value, fill: c.link.withOpacity(.1).value)
      else ...<DrawnShape>[
        for (final (int from, int to) in shown.links)
          if ((shown.positionOf(from), shown.positionOf(to)) case (final RouteNode a, final RouteNode b))
            _link(a, b, steep.containsKey((from, to)) ? warns : (shown.order == 'random' ? c.link.withOpacity(.45).value : line), arrow: shown.order == 'sequence'),
        for (final (int from, int to) in shown.junctionLinks)
          if ((shown.positionOf(from), shown.positionOf(to)) case (final RouteNode a, final RouteNode b)) DrawnLine(<(double, double)>[(a.x, a.z), (b.x, b.z)], c.accent.value, width: 1.5, dashes: const <double>[5, 4]),
      ],
      for (final BlockedLeg each in blocked)
        DrawnLine(<(double, double)>[(each.from.x, each.from.z), (each.to.x, each.to.z)], c.problem.value, width: 3, dashes: const <double>[6, 4]),
      if (walker.origin case final (double, double, double) origin) ...originShapes(c, walker.name ?? '', origin.$1, origin.$3),
    ];
  }

  static DrawnShape _link(RouteNode a, RouteNode b, int color, {required bool arrow}) =>
      arrow ? DrawnArrow(a.x, a.z, b.x, b.z, color, width: 2, middle: true) : DrawnLine(<(double, double)>[(a.x, a.z), (b.x, b.z)], color, width: 2);
}
