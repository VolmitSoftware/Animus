import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../host/slots.dart';
import 'map_camera.dart';
import 'map_grid.dart';
import 'map_view.dart';

/// A place on a map.
final class MapPoint {
  const MapPoint(this.name, this.x, this.z, {this.sign = ''});

  final String name;
  final double x, z;

  /// The number or letter in its marker.
  final String sign;
}

/// A few places seen from above, in a row of a form: move them, add one.
class MapField extends StatefulWidget {
  const MapField({required this.id, required this.label, required this.points, required this.onMoved, this.origin, this.onAdded, this.onNudged, this.onRemoved, this.picked, this.onPicked, this.empty, super.key});

  final String id, label;
  final List<MapPoint> points;
  final void Function(int index, double x, double z) onMoved;

  /// The name and place of what the points are around, such as the NPC.
  final (String, double, double)? origin;

  /// Adds a place there. Null for a map without a way to add.
  final void Function(double x, double z)? onAdded;
  final void Function(int index, double dx, double dz)? onNudged;
  final ValueChanged<int>? onRemoved;
  final int? picked;
  final ValueChanged<int?>? onPicked;

  /// What the map says without a place.
  final String? empty;

  @override
  State<MapField> createState() => _MapFieldState();
}

class _MapFieldState extends State<MapField> {
  final MapCamera _camera = MapCamera();

  static const BoxStyle _frame = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(220), corners: BoxCorners.all(Length.px(6)), overflowX: BoxOverflow.clip, overflowY: BoxOverflow.clip);

  @override
  Widget build(BuildContext context) {
    final (String, double, double)? origin = widget.origin;
    final void Function(int, double, double)? nudge = widget.onNudged;
    final ValueChanged<int>? remove = widget.onRemoved;
    final ValueChanged<int?>? pick = widget.onPicked;
    return StyledBox(styles: <BoxStyle>[
      _frame,
      BoxStyle(border: BoxLines.all(BoxLine(1, WorkColors.of(context).border)))
    ], children: <Widget>[
      MapView(
        id: widget.id,
        label: widget.label,
        camera: _camera,
        area: areaAround(<(double, double)>[for (final MapPoint each in widget.points) (each.x, each.z), if (origin != null) (origin.$2, origin.$3)]),
        markers: <MapMarker>[for (final (int index, MapPoint point) in widget.points.indexed) MapMarker(index, point.name, point.x, point.z, sign: point.sign)],
        shapes: origin == null ? null : (WorkColors c, MapDrag? _) => originShapes(c, origin.$1, origin.$2, origin.$3),
        picked: widget.picked,
        onPicked: pick == null ? null : (Object? id) => pick(id as int?),
        onMoved: (Object id, double x, double z) => widget.onMoved(id as int, x, z),
        onPressed: widget.onAdded,
        onNudged: nudge == null ? null : (Object id, double dx, double dz) => nudge(id as int, dx, dz),
        onRemoved: remove == null ? null : (Object id) => remove(id as int),
        empty: widget.empty,
      ),
    ]);
  }
}

/// The mark of the NPC with its name, for a place that is not to be pressed.
List<DrawnShape> originShapes(WorkColors c, String name, double x, double z) => <DrawnShape>[
      DrawnCircle(x, z, 7, c.panel.value, width: 2, fill: c.ink.value, pixels: true),
      DrawnText(name, x, z, c.ink.value, dy: 17, halo: c.inset.value, centered: true),
    ];
