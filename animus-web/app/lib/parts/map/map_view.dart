import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../host/slots.dart';
import '../../logic/gui/gui_json.dart' show jsonNumber;
import '../../logic/npc/route_model.dart' show RouteBounds, snapBlock;
import 'map_camera.dart';
import 'map_grid.dart';

/// Something to press on a map.
final class MapMarker {
  const MapMarker(this.id, this.name, this.x, this.z, {this.sign = '', this.diamond = false, this.warns = false, this.hint, this.moves = true});

  /// Tells it from the others, also between two builds.
  final Object id;

  /// What a screen reader says, such as "Point 3".
  final String name;
  final double x, z;

  /// The few letters in it.
  final String sign;

  /// Drawn as a diamond instead of a circle.
  final bool diamond;
  final bool warns;

  /// What more there is to say under the pointer.
  final String? hint;
  final bool moves;

  @override
  bool operator ==(Object other) =>
      other is MapMarker && other.id == id && other.name == name && other.x == x && other.z == z && other.sign == sign && other.diamond == diamond && other.warns == warns && other.hint == hint && other.moves == moves;

  @override
  int get hashCode => Object.hash(id, name, x, z, sign, diamond, warns, hint, moves);
}

/// A marker on its way under the pointer.
typedef MapDrag = ({Object id, double x, double z});

/// The world from above, with north up: drawn lines, and markers that the
/// pointer and the keyboard can pick, move and take away.
class MapView extends StatefulWidget {
  const MapView({
    required this.id,
    required this.label,
    required this.camera,
    required this.area,
    required this.markers,
    this.shapes,
    this.ground,
    this.picked,
    this.onPicked,
    this.onMoved,
    this.onPressed,
    this.onNudged,
    this.onRemoved,
    this.onKey,
    this.empty,
    this.over,
    super.key,
  });

  /// The id of the box. A marker has the id `<id>-<its id>`.
  final String id;
  final String label;
  final MapCamera camera;

  /// Everything that should be in sight.
  final RouteBounds area;
  final List<MapMarker> markers;

  /// What lies between the ground and the markers, also while a marker moves.
  final List<DrawnShape> Function(WorkColors colors, MapDrag? drag)? shapes;
  final DrawnGround? ground;
  final Object? picked;

  /// Null leaves the picked one.
  final ValueChanged<Object?>? onPicked;

  /// A marker was put down on a whole block.
  final void Function(Object id, double x, double z)? onMoved;

  /// A press on the ground. Null for a map where it only picks nothing.
  final void Function(double x, double z)? onPressed;

  /// An arrow key on a marker, by a quarter of a block or by a whole one.
  final void Function(Object id, double dx, double dz)? onNudged;
  final ValueChanged<Object>? onRemoved;

  /// Hears the keys that the map has no use for.
  final KeyHandler? onKey;

  /// What a map without markers says.
  final String? empty;

  /// What moves over the markers. It hears no press.
  final Widget Function(MapCamera camera)? over;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  MapDrag? _drag;

  /// Where the pointer went down, and where the marker was then.
  PointerSpot? _from;
  (double, double) _was = (0, 0);

  /// The ground under the pointer moves with it.
  PointerSpot? _pan;
  bool _onMarker = false;

  @override
  void initState() {
    widget.camera
      ..attach(_moved)
      ..follow(widget.area, _places);
  }

  @override
  void didUpdateWidget(MapView oldWidget) {
    if (!identical(oldWidget.camera, widget.camera)) {
      oldWidget.camera.detach();
      widget.camera.attach(_moved);
    }
    if (_drag == null) widget.camera.follow(widget.area, _places);
  }

  List<(double, double)> get _places => <(double, double)>[for (final MapMarker each in widget.markers) (each.x, each.z)];

  @override
  void dispose() => widget.camera.detach();

  void _moved() => setState(() {});

  String _idOf(Object id) => mapMarkerId(widget.id, id);

  void _size(double width, double height) {
    if (!mounted || width == widget.camera.width && height == widget.camera.height) return;
    setState(() => widget.camera.resize(width, height));
  }

  BoxDrag _dragOf(MapMarker marker) => BoxDrag(
        slack: 4,
        onPress: (PointerSpot spot) {
          _onMarker = true;
          _from = spot;
          _was = (marker.x, marker.z);
        },
        onMove: (PointerSpot spot) {
          final PointerSpot? from = _from;
          if (!spot.drags || from == null || !marker.moves || widget.onMoved == null) return;
          final double scale = widget.camera.view.scale;
          final MapDrag next = (id: marker.id, x: snapBlock(_was.$1 + (spot.x - from.x) / scale), z: snapBlock(_was.$2 + (spot.y - from.y) / scale));
          if (next != _drag) setState(() => _drag = next);
        },
        onRelease: (PointerSpot? spot) {
          _onMarker = false;
          final MapDrag? drag = _drag;
          _from = null;
          if (drag == null) return;
          setState(() => _drag = null);
          if (spot != null && (drag.x, drag.z) != _was) widget.onMoved!(drag.id, drag.x, drag.z);
        },
      );

  late final BoxDrag _groundDrag = BoxDrag(
    slack: 4,
    onPress: (PointerSpot spot) => _pan = _onMarker ? null : spot,
    onMove: (PointerSpot spot) {
      final PointerSpot? from = _pan;
      if (from == null || !spot.drags) return;
      setState(() => widget.camera.pan(spot.x - from.x, spot.y - from.y));
      _pan = spot;
    },
    onRelease: (PointerSpot? spot) {
      final PointerSpot? from = _pan;
      _pan = null;
      if (from == null || spot == null || spot.drags) {
        if (from != null) setState(() {});
        return;
      }
      final BoxArea? box = PageWindow.of(context).areaOf(widget.id);
      if (box == null) return;
      final (double x, double z) = widget.camera.at(spot.x - box.left, spot.y - box.top);
      if (widget.onPressed case final void Function(double x, double z) add) {
        add(snapBlock(x), snapBlock(z));
      } else {
        widget.onPicked?.call(null);
      }
      // A press gives nothing on the map the focus, and the keys need one.
      final PageWindow window = PageWindow.of(context);
      window.afterBuild(() {
        if (mounted && !window.holdsFocus(widget.id)) window.focus(widget.id, scrolls: false);
      });
    },
  );

  bool _markerKey(MapMarker marker, KeyPress press) {
    if (press.control || press.meta || press.alt) return false;
    final double step = press.shift ? 1 : .25;
    final (double, double)? way = switch (press.key) {
      BoxKey.arrowLeft => (-step, 0),
      BoxKey.arrowRight => (step, 0),
      BoxKey.arrowUp => (0, -step),
      BoxKey.arrowDown => (0, step),
      _ => null,
    };
    if (way != null && marker.moves && widget.onNudged != null) {
      widget.onNudged!(marker.id, way.$1, way.$2);
      return true;
    }
    if ((press.key == BoxKey.delete || press.key == BoxKey.backspace) && widget.onRemoved != null) {
      widget.onRemoved!(marker.id);
      return true;
    }
    return false;
  }

  bool _key(KeyPress press) {
    if (press.control || press.meta || press.alt) return false;
    switch (press.character) {
      case '+' || '=':
        widget.camera.zoom(1.5);
      case '-':
        widget.camera.zoom(1 / 1.5);
      case '0':
        widget.camera.fit();
      default:
        if (press.key == BoxKey.escape && _drag != null) {
          _from = null;
          setState(() => _drag = null);
          return true;
        }
        return widget.onKey?.call(press) ?? false;
    }
    return true;
  }

  /// Without Ctrl or Cmd the wheel scrolls the page, until something on the map
  /// has the focus.
  bool _wheel(WheelTurn turn) {
    final PageWindow window = PageWindow.of(context);
    if (!turn.keys.control && !turn.keys.meta && !window.holdsFocus(widget.id)) return false;
    final BoxArea? box = window.areaOf(widget.id);
    if (box == null) return false;
    widget.camera.zoom(math.exp(-turn.down * .0025), around: (turn.x - box.left, turn.y - box.top));
    return true;
  }

  void _focused(MapMarker marker) {
    final PageWindow window = PageWindow.of(context);
    if (!window.showsFocus) return;
    final DrawnView before = widget.camera.view;
    widget.camera.show(marker.x, marker.z);
    if (widget.camera.view != before) setState(() {});
  }

  static const BoxStyle _box = BoxStyle(position: BoxPosition.relative, grow: 1, minHeight: Length.zero, minWidth: Length.zero, overflowX: BoxOverflow.clip, overflowY: BoxOverflow.clip, textPicking: TextPicking.none);
  static const BoxStyle _pannable = BoxStyle(cursor: BoxCursor.grab, touchPanning: TouchPanning.vertical);
  static const BoxStyle _panning = BoxStyle(cursor: BoxCursor.grabbing, touchPanning: TouchPanning.none);
  static const BoxStyle _adding = BoxStyle(cursor: BoxCursor.crosshair, touchPanning: TouchPanning.vertical);
  static const BoxStyle _free = BoxStyle(touchPanning: TouchPanning.none);
  static const BoxStyle _north = BoxStyle(position: BoxPosition.absolute, top: Length.px(10), right: Length.px(44), fontSize: Length.px(11), weight: 600, catchesPointer: false);
  static const BoxStyle _corner = BoxStyle(position: BoxPosition.absolute, right: Length.px(8), top: Length.px(8), display: BoxDisplay.flex, direction: FlexDirection.column, corners: BoxCorners.all(Length.px(6)), layer: 3, cursor: BoxCursor.normal);
  static const BoxStyle _empty = BoxStyle(position: BoxPosition.absolute, left: Length.px(16), right: Length.px(16), top: Length.percent(50), display: BoxDisplay.flex, justify: BoxAlign.center, catchesPointer: false, textAlign: TextAlign.center);
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(10), vertical: Length.px(4)), corners: BoxCorners.all(Length.px(6)));

  /// Whether the numbers would cover each other.
  bool get _crowded {
    if (widget.markers.length < 2) return false;
    double left = double.infinity, right = -left, top = left, bottom = -left;
    for (final MapMarker each in widget.markers) {
      if (each.x < left) left = each.x;
      if (each.x > right) right = each.x;
      if (each.z < top) top = each.z;
      if (each.z > bottom) bottom = each.z;
    }
    final double scale = widget.camera.view.scale;
    return ((right - left) * scale + 40) * ((bottom - top) * scale + 40) < widget.markers.length * 26 * 26 && widget.markers.length > 40;
  }

  String get _says {
    final RouteBounds at = widget.area;
    return '${widget.label}. X ${jsonNumber(at.minX.roundToDouble())} to ${jsonNumber(at.maxX.roundToDouble())}, Z ${jsonNumber(at.minZ.roundToDouble())} to ${jsonNumber(at.maxZ.roundToDouble())}. North is up.';
  }

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final MapCamera camera = widget.camera;
    final bool crowded = _crowded;
    return StyledBox(
      id: widget.id,
      semantics: BoxSemantics(role: BoxRole.group, label: _says),
      drag: _groundDrag,
      onKey: _key,
      onWheel: _wheel,
      styles: <BoxStyle>[
        _box,
        _pan != null ? _panning : (widget.onPressed == null ? _pannable : _adding),
        if (camera.held) _free,
        BoxStyle(background: c.inset),
      ],
      children: <Widget>[
        PlatformSlot<Drawing>(
          drawingSlot,
          Drawing(
            <DrawnShape>[
              ...gridShapes(camera, line: _faded(c.ink, widget.ground == null ? .08 : .16), axis: _faded(c.ink, .32), ink: c.muted.value, ground: c.inset.value),
              ...?widget.shapes?.call(c, _drag),
            ],
            view: camera.view,
            ground: widget.ground,
            onSize: _size,
          ),
          fallback: const StyledBox(),
        ),
        StyledBox.text('N', semantics: const BoxSemantics(hidden: true), styles: <BoxStyle>[_north, BoxStyle(color: c.muted)]),
        for (final MapMarker marker in widget.markers) _place(marker, crowded: crowded),
        ?widget.over?.call(camera),
        if (widget.markers.isEmpty)
          if (widget.empty case final String empty)
            StyledBox(styles: const <BoxStyle>[
              _empty
            ], children: <Widget>[
              StyledBox.text(empty, styles: <BoxStyle>[_words, BoxStyle(background: c.panel, color: c.muted)]),
            ]),
        StyledBox(
          // The ground does not hear a press on these.
          drag: BoxDrag(onPress: (PointerSpot _) => _onMarker = true, onRelease: (PointerSpot? _) => _onMarker = false),
          semantics: BoxSemantics(role: BoxRole.group, label: '${widget.label}, zoom'),
          styles: <BoxStyle>[_corner, BoxStyle(background: c.panel, border: BoxLines.all(BoxLine(1, c.border)))],
          children: <Widget>[
            IconButton(icon: ArcaneIcon.zoomIn(size: IconSize.sm), tooltip: 'Zoom in', size: ButtonSize.iconSm, onPressed: () => camera.zoom(1.5)),
            IconButton(icon: ArcaneIcon.zoomOut(size: IconSize.sm), tooltip: 'Zoom out', size: ButtonSize.iconSm, onPressed: () => camera.zoom(1 / 1.5)),
            IconButton(icon: ArcaneIcon.maximize(size: IconSize.sm), tooltip: 'Fit', size: ButtonSize.iconSm, onPressed: camera.fit),
          ],
        ),
      ],
    );
  }

  static int _faded(Color color, double part) => color.withOpacity(part).value;

  Widget _place(MapMarker marker, {required bool crowded}) {
    final MapDrag? drag = _drag?.id == marker.id ? _drag : null;
    final MapCamera camera = widget.camera;
    final (double left, double top) = camera.view.toBox(drag?.x ?? marker.x, drag?.z ?? marker.z, camera.width, camera.height);
    final bool picked = widget.picked == marker.id;
    // A place far outside keeps its button, so that Tab reaches it.
    final double x = left.clamp(-60, camera.width + 60).toDouble(), y = top.clamp(-60, camera.height + 60).toDouble();
    return WorkMemo(
      key: ValueKey<Object>(marker.id),
      inputs: (marker, x, y, picked, drag != null, crowded),
      builder: () => _Marker(
        marker,
        id: _idOf(marker.id),
        left: x,
        top: y,
        picked: picked,
        small: crowded && !picked,
        drag: _dragOf(marker),
        onTap: () {
          widget.onPicked?.call(widget.picked == marker.id ? null : marker.id);
          // Safari gives a button no focus for a press.
          PageWindow.of(context).focus(_idOf(marker.id), scrolls: false);
        },
        onKey: (KeyPress press) => _markerKey(marker, press),
        onFocus: (bool inside) {
          if (inside) _focused(marker);
        },
      ),
    );
  }
}

/// The id of the button of a marker, to give it the focus.
String mapMarkerId(String map, Object id) => '$map-${'$id'.replaceAll(RegExp('[^A-Za-z0-9]+'), ' ').trim().replaceAll(' ', '-')}';

class _Marker extends StatelessWidget {
  const _Marker(this.marker, {required this.id, required this.left, required this.top, required this.picked, required this.small, required this.drag, required this.onTap, required this.onKey, required this.onFocus});

  final MapMarker marker;
  final String id;
  final double left, top;
  final bool picked, small;
  final BoxDrag drag;
  final VoidCallback onTap;
  final KeyHandler onKey;
  final ValueChanged<bool> onFocus;

  static const BoxStyle _place = BoxStyle(position: BoxPosition.absolute, layer: 1);
  static const BoxStyle _over = BoxStyle(layer: 2);
  static const BoxStyle _hit = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    position: BoxPosition.absolute,
    width: Length.px(28),
    height: Length.px(28),
    left: Length.px(-14),
    top: Length.px(-14),
    corners: BoxCorners.all(Length.px(14)),
    cursor: BoxCursor.pointer,
    touchPanning: TouchPanning.none,
    on: <BoxOn>[
      BoxOn(BoxWhen.coarsePointer, BoxStyle(width: Length.px(44), height: Length.px(44), left: Length.px(-22), top: Length.px(-22))),
    ],
  );
  static const BoxStyle _dot = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, minWidth: Length.px(20), height: Length.px(20), padding: Insets.symmetric(horizontal: Length.px(3)), corners: BoxCorners.all(Length.px(10)));
  static const BoxStyle _diamond = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, width: Length.px(17), height: Length.px(17), corners: BoxCorners.all(Length.px(3)), transform: <BoxTransform>[Turn(45)]);
  static const BoxStyle _upright = BoxStyle(transform: <BoxTransform>[Turn(-45)]);
  static const BoxStyle _tiny = BoxStyle(minWidth: Length.px(9), width: Length.px(9), height: Length.px(9), padding: Insets.zero);
  static const BoxStyle _sign = BoxStyle(fontSize: Length.px(11), weight: 600, leading: 1, tabularFigures: true);
  static const BoxStyle _warning = BoxStyle(position: BoxPosition.absolute, right: Length.px(-1), top: Length.px(-1), width: Length.px(10), height: Length.px(10), corners: BoxCorners.all(Length.px(5)));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final BoxStyle look = BoxStyle(
      background: picked ? c.accent : c.panel,
      color: picked ? c.onAccent : c.ink,
      border: BoxLines.all(BoxLine(1.5, picked ? c.panel : (marker.diamond ? c.muted : c.link))),
      on: <BoxOn>[
        BoxOn(const BoxWhen.around('mark', BoxState.hovered), BoxStyle(border: BoxLines.all(BoxLine(1.5, picked ? c.panel : c.ink)))),
        BoxOn(const BoxWhen.around('mark', BoxState.focused), BoxStyle(outline: BoxLine(2, c.ring), outlineGap: 2)),
      ],
    );
    final Widget sign = small || marker.sign.isEmpty ? const StyledBox() : StyledBox.text(marker.sign, styles: const <BoxStyle>[_sign]);
    return StyledBox(styles: <BoxStyle>[
      _place,
      if (picked) _over,
    ], moving: BoxStyle(left: Length.px(left), top: Length.px(top)), children: <Widget>[
      StyledBox(
        id: id,
        tag: BoxTag.button,
        groups: const <String>['mark'],
        title: marker.hint == null ? marker.name : '${marker.name}: ${marker.hint}',
        semantics: BoxSemantics(label: marker.hint == null ? marker.name : '${marker.name}: ${marker.hint}', pressed: picked),
        drag: drag,
        onTap: onTap,
        onKey: onKey,
        onFocus: onFocus,
        styles: const <BoxStyle>[_hit],
        children: <Widget>[
          if (marker.diamond)
            StyledBox(styles: <BoxStyle>[_diamond, if (small) _tiny, look], children: <Widget>[StyledBox(styles: const <BoxStyle>[_upright], children: <Widget>[sign])])
          else
            StyledBox(styles: <BoxStyle>[_dot, if (small) _tiny, look], children: <Widget>[sign]),
          if (marker.warns && !small) StyledBox(styles: <BoxStyle>[_warning, BoxStyle(background: c.warning, border: BoxLines.all(BoxLine(1, c.panel)))]),
        ],
      ),
    ]);
  }
}
