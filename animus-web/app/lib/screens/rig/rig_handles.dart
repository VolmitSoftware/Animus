import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';
import 'package:block_stage/block_stage.dart' show ScreenPoint, StageFrame, Vector3;

import '../../host/slots.dart';
import '../../logic/rig_edit.dart';
import '../../logic/rig_gizmo_edit.dart';
import '../../logic/rig_sampler.dart' hide Vector3;
import '../../logic/rig_view.dart';
import '../../parts/game_colors.dart';
import 'rig_edits.dart';
import 'rig_work.dart';

/// Arms of the handles are this long in blocks.
const double _armBlocks = 0.45;

/// Degrees for each pixel of a drag that turns a bone.
const double _degreesPerPixel = 0.75;

/// How near to a bone a press picks it, in pixels.
const double _reach = 14;

/// Pixels between a joint and its name.
const double _aside = 8;

const List<String> _axes = <String>['X', 'Y', 'Z'];

/// Where the bones of [work] are on its stage; null behind the eye.
Map<String, ScreenPoint?> _placesOf(RigWork work) {
  final StageFrame view = work.stage.view;
  return <String, ScreenPoint?>{
    for (final MapEntry<String, BonePose> each in work.poses.entries)
      if (work.shows(each.key)) each.key: view.locate(work.placeOf(each.value)),
  };
}

/// The bone whose joint is under the point ([x], [y]) of the stage, the
/// nearest of those in reach.
String? jointAt(RigWork work, double x, double y) {
  String? found;
  double best = _reach * _reach;
  for (final MapEntry<String, ScreenPoint?> each in _placesOf(work).entries) {
    if (each.value case final ScreenPoint at) {
      final double far = (at.x - x) * (at.x - x) + (at.y - y) * (at.y - y);
      if (far < best || far == best && each.key == work.bone) {
        best = far;
        found = each.key;
      }
    }
  }
  return found;
}

/// The directions of the axes of [affine] in blocks, each one long.
List<Vector3> _axesOf(Affine? affine) => <Vector3>[
      for (int axis = 0; axis < 3; axis++)
        if (affine == null) _plain[axis] else _long(Vector3(affine.m[axis], affine.m[4 + axis], affine.m[8 + axis]), axis),
    ];

const List<Vector3> _plain = <Vector3>[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)];

Vector3 _long(Vector3 way, int axis) => way.length < 1e-9 ? _plain[axis] : way * (1 / way.length);

/// The bones as points with lines between them, and three handles on the one
/// that is picked. They follow the camera.
class RigHandles extends StatefulWidget {
  const RigHandles(this.edits, {super.key});

  final RigEdits edits;

  @override
  State<RigHandles> createState() => _RigHandlesState();
}

/// A handle that is held: the way of its axis on the page, and the rig as it
/// was when the pointer came down.
final class _Hold {
  _Hold(this.axis, this.bone, this.from, this.wayX, this.wayY, this.arm, this.rig, this.animation, this.poses);

  final int axis;
  final String bone;
  final PointerSpot from;
  final double wayX, wayY;

  /// How long the arm really is, in pixels.
  final double arm;
  final JsonMap rig;
  final JsonMap? animation;
  final Map<String, BonePose> poses;

  double along(PointerSpot spot) => (spot.x - from.x) * wayX + (spot.y - from.y) * wayY;

  double amount(GizmoMode mode, PointerSpot spot) => switch (mode) {
        GizmoMode.move => along(spot) / arm * _armBlocks,
        GizmoMode.rotate => along(spot) * _degreesPerPixel,
        GizmoMode.scale => 1 + along(spot) / arm,
      };
}

typedef _Handle = ({int axis, double x, double y, double wayX, double wayY, double arm});

class _RigHandlesState extends State<RigHandles> {
  _Hold? _hold;

  /// The handles of the frame before. One that is held stays although it has
  /// left the picture, or the drag would end.
  List<_Handle> _last = const <_Handle>[];

  RigWork get _work => widget.edits.work;

  @override
  void initState() {
    _work.stage.addListener(_follow);
    _work.follow(_follow);
  }

  @override
  void didUpdateWidget(RigHandles oldWidget) {
    if (identical(oldWidget.edits.work, _work)) return;
    oldWidget.edits.work.stage.removeListener(_follow);
    oldWidget.edits.work.leave(_follow);
    _work.stage.addListener(_follow);
    _work.follow(_follow);
    _hold = null;
  }

  @override
  void dispose() {
    _work.stage.removeListener(_follow);
    _work.leave(_follow);
  }

  void _follow() {
    if (mounted) setState(() {});
  }

  List<_Handle> _handles(Map<String, ScreenPoint?> places, {required bool touch}) {
    final RigWork work = _work;
    final String? bone = work.bone;
    final BonePose? pose = bone == null ? null : work.poses[bone];
    final ScreenPoint? origin = places[bone];
    if (pose == null || origin == null) return const <_Handle>[];
    final double width = work.stage.widthPx, height = work.stage.heightPx;
    final String? parent = parentOf(boneById(work.rig, bone!) ?? const <String, Object?>{});
    // A bone moves along the axes of the one it hangs from.
    final List<Vector3> axes = _axesOf(work.mode == GizmoMode.move ? (parent == null ? null : work.poses[parent]?.model) : pose.model);
    final Vector3 at = work.placeOf(pose);
    final StageFrame view = work.stage.view;
    final List<ScreenPoint?> ends = <ScreenPoint?>[for (final Vector3 axis in axes) view.locate(at + axis * _armBlocks)];
    return <_Handle>[
      for (final HandleSpot spot in placeHandles(
        origin.x,
        origin.y,
        <(double, double)?>[for (final ScreenPoint? end in ends) end == null ? null : (end.x, end.y)],
        width,
        height,
        gap: touch ? gizmoTouchGap : gizmoHandleGap,
        minArm: touch ? gizmoTouchArm : gizmoMinArm,
      ))
        _handle(spot, origin, ends[spot.axis]!),
    ];
  }

  /// It is dragged along the arm as drawn, at the rate of its true length.
  static _Handle _handle(HandleSpot spot, ScreenPoint origin, ScreenPoint end) {
    final double dx = spot.x - origin.x, dy = spot.y - origin.y, shown = math.sqrt(dx * dx + dy * dy);
    final double ex = end.x - origin.x, ey = end.y - origin.y;
    return (axis: spot.axis, x: spot.x, y: spot.y, wayX: shown < 1e-6 ? 1 : dx / shown, wayY: shown < 1e-6 ? 0 : dy / shown, arm: math.max(math.sqrt(ex * ex + ey * ey), gizmoMinArm));
  }

  BoxDrag _dragOf(_Handle handle) => BoxDrag(
        slack: 2,
        onPress: (PointerSpot spot) {
          final RigEdits edits = widget.edits;
          edits.work.hold();
          _hold = _Hold(handle.axis, edits.work.bone!, spot, handle.wayX, handle.wayY, handle.arm, edits.rig, edits.animation, edits.work.poses);
          _follow();
        },
        onMove: (PointerSpot spot) {
          final _Hold? hold = _hold;
          if (hold == null || !spot.drags) return;
          widget.edits.drag(hold.rig, hold.animation, hold.bone, hold.axis, hold.amount(_work.mode, spot), hold.poses);
        },
        onRelease: (PointerSpot? spot) {
          final _Hold? hold = _hold;
          _hold = null;
          if (hold == null) return;
          spot == null ? _work.endPreview() : widget.edits.drop(hold.bone);
          _follow();
        },
      );

  bool _key(int axis, KeyPress press) {
    if (press.control || press.meta || press.alt) return false;
    if (press.key == BoxKey.escape && _hold != null) {
      _hold = null;
      _work.endPreview();
      return true;
    }
    final int way = switch (press.key) {
      BoxKey.arrowRight || BoxKey.arrowUp => 1,
      BoxKey.arrowLeft || BoxKey.arrowDown => -1,
      _ => 0,
    };
    if (way == 0) return false;
    widget.edits.nudge(axis, way, fine: press.shift);
    return true;
  }

  static const BoxStyle _over = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero, overflowX: BoxOverflow.hidden, overflowY: BoxOverflow.hidden, layer: 2, catchesPointer: false);
  static const BoxStyle _picture = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero, catchesPointer: false);
  static const BoxStyle _hit = BoxStyle(
    position: BoxPosition.absolute,
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    corners: BoxCorners.all(Length.px(22)),
    outline: BoxLine.none,
    cursor: BoxCursor.grab,
    touchPanning: TouchPanning.none,
    catchesPointer: true,
    textPicking: TextPicking.none,
  );
  static const BoxStyle _knob = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, width: Length.px(20), height: Length.px(20), fontSize: Length.px(11), weight: 700, leading: 1);
  static const BoxStyle _round = BoxStyle(corners: BoxCorners.all(Length.px(10)));
  static const BoxStyle _square = BoxStyle(corners: BoxCorners.all(Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final RigWork work = _work;
    final double width = work.stage.widthPx, height = work.stage.heightPx;
    if (width <= 0 || height <= 0) return const StyledBox();
    final WorkColors c = WorkColors.of(context);
    final PageWindow window = PageWindow.of(context);
    final bool touch = !window.hovers || window.width <= WorkSize.narrow;
    final Map<String, ScreenPoint?> places = _placesOf(work);
    final List<_Handle> now = _handles(places, touch: touch);
    if (_hold case final _Hold hold when !now.any((_Handle each) => each.axis == hold.axis)) {
      now.addAll(_last.where((_Handle each) => each.axis == hold.axis));
    }
    _last = now;
    final List<Color> tones = <Color>[c.problem, c.success, GameColors.text['blue']!];
    final double size = touch ? 44 : 28;
    final String? bone = work.bone;
    return StyledBox(styles: const <BoxStyle>[
      _over
    ], children: <Widget>[
      StyledBox(
        semantics: BoxSemantics.decoration,
        styles: const <BoxStyle>[_picture],
        children: <Widget>[
          PlatformSlot<Drawing>(
            drawingSlot,
            Drawing(_shapes(c, places, now, tones), view: DrawnView(width / 2, height / 2, 1)),
            fallback: const StyledBox(),
          ),
        ],
      ),
      for (final String name in <String>{?bone, ?work.under})
        if (places[name] case final ScreenPoint at)
          StyledBox(
            key: ValueKey<String>(name),
            styles: <BoxStyle>[_name, BoxStyle(background: c.panel, color: c.ink)],
            moving: BoxStyle(left: Length.px(at.x + _aside), top: Length.px(at.y + _aside)),
            children: <Widget>[StyledBox.text(name)],
          ),
      for (final _Handle each in now)
        StyledBox(
          key: ValueKey<int>(each.axis),
          id: 'rig-handle-${_axes[each.axis].toLowerCase()}',
          semantics: BoxSemantics(role: BoxRole.button, label: '${work.mode.label} $bone along ${_axes[each.axis]}'),
          tabIndex: 0,
          drag: _dragOf(each),
          onKey: (KeyPress press) => _key(each.axis, press),
          onFocus: (bool inside) {
            if (!inside) widget.edits.editor.store.endStep();
          },
          styles: <BoxStyle>[
            _hit,
            BoxStyle(
              width: Length.px(size),
              height: Length.px(size),
              on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: touch ? -8 : 0))],
            ),
          ],
          moving: BoxStyle(left: Length.px(each.x - size / 2), top: Length.px(each.y - size / 2)),
          children: <Widget>[
            StyledBox.text(
              _axes[each.axis],
              styles: <BoxStyle>[
                _knob,
                work.mode == GizmoMode.scale ? _square : _round,
                BoxStyle(background: c.panel, color: c.ink, border: BoxLines.all(BoxLine(2, tones[each.axis]))),
              ],
            ),
          ],
        ),
    ]);
  }

  static const BoxStyle _name = BoxStyle(
    position: BoxPosition.absolute,
    padding: Insets.symmetric(horizontal: Length.px(4), vertical: Length.px(1)),
    corners: BoxCorners.all(Length.px(4)),
    fontSize: Length.px(12),
    whiteSpace: WhiteSpace.nowrap,
    catchesPointer: false,
    layer: 1,
  );

  List<DrawnShape> _shapes(WorkColors c, Map<String, ScreenPoint?> places, List<_Handle> handles, List<Color> tones) {
    final RigWork work = _work;
    final int ink = c.ink.value, ground = c.panel.value, accent = c.accent.value;
    final ScreenPoint? origin = places[work.bone];
    return <DrawnShape>[
      for (final JsonMap each in bonesOf(work.rig))
        if ((places['${each['id']}'], places[parentOf(each)]) case (final ScreenPoint at, final ScreenPoint from)) ...<DrawnShape>[
          // A light line under a dark one reads on any ground.
          DrawnLine(<(double, double)>[(from.x, from.y), (at.x, at.y)], ground, width: 3.5),
          DrawnLine(<(double, double)>[(from.x, from.y), (at.x, at.y)], ink),
        ],
      if (origin != null)
        for (final _Handle each in handles) DrawnLine(<(double, double)>[(origin.x, origin.y), (each.x, each.y)], tones[each.axis].value, width: 2.5),
      for (final MapEntry<String, ScreenPoint?> each in places.entries)
        if (each.value case final ScreenPoint at)
          DrawnCircle(at.x, at.y, each.key == work.bone ? 6 : 4, ink, fill: each.key == work.bone ? accent : ground, pixels: true),
    ];
  }
}
