import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';
import 'package:block_stage/block_stage.dart' show ScreenPoint;

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/place.dart' show wrapDegrees;
import '../../parts/form/setting_row.dart' show changeStep;
import 'npc_figure.dart';

/// A handle at the end of the arc on the ground that turns an NPC.
class FacingHandle extends StatefulWidget {
  const FacingHandle(this.file, this.figure, {super.key});

  final FileContext file;
  final NpcFigure figure;

  @override
  State<FacingHandle> createState() => _FacingHandleState();
}

class _FacingHandleState extends State<FacingHandle> {
  static const String _path = r'$.position.yaw';

  /// Where the pointer took it, and where it was then.
  (PointerSpot, ScreenPoint)? _held;

  @override
  void initState() => _watch(widget.figure);

  @override
  void didUpdateWidget(FacingHandle oldWidget) {
    if (identical(oldWidget.figure, widget.figure)) return;
    _leave(oldWidget.figure);
    _watch(widget.figure);
  }

  @override
  void dispose() => _leave(widget.figure);

  void _watch(NpcFigure figure) {
    figure.stage.addListener(_follow);
    figure.script.clock.addListener(_follow);
  }

  void _leave(NpcFigure figure) {
    figure.stage.removeListener(_follow);
    figure.script.clock.removeListener(_follow);
  }

  void _follow() {
    if (mounted) setState(() {});
  }

  double get _yaw => asDouble(widget.file.latest.at(_path)) ?? 0;

  void _turn(double yaw) {
    final double next = wrapDegrees(yaw.roundToDouble());
    if (next != _yaw) widget.file.latest.edit(_path, jsonNumber(next), step: changeStep('Facing'), coalesce: _path);
  }

  void _done() {
    _held = null;
    widget.file.store.endStep();
  }

  BoxDrag _drag(ScreenPoint at) => BoxDrag(
        slack: 2,
        onPress: (PointerSpot spot) => _held = (spot, at),
        onMove: (PointerSpot spot) {
          final (PointerSpot, ScreenPoint)? held = _held;
          if (held == null || !spot.drags) return;
          _turn(widget.figure.facingAt(held.$2.x + spot.x - held.$1.x, held.$2.y + spot.y - held.$1.y));
        },
        onRelease: (PointerSpot? _) => _done(),
      );

  bool _key(KeyPress press) {
    if (press.control || press.meta || press.alt) return false;
    final double by = press.shift ? 1 : 15;
    switch (press.key) {
      case BoxKey.arrowRight || BoxKey.arrowUp:
        _turn(_yaw + by);
      case BoxKey.arrowLeft || BoxKey.arrowDown:
        _turn(_yaw - by);
      default:
        return false;
    }
    return true;
  }

  static const BoxStyle _over = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero, overflowX: BoxOverflow.hidden, overflowY: BoxOverflow.hidden, layer: 2, catchesPointer: false);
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

  @override
  Widget build(BuildContext context) {
    final NpcFigure figure = widget.figure;
    final ScreenPoint? at = figure.stage.widthPx > 0 && !figure.busy ? figure.stage.locate(figure.tip) : null;
    if (at == null) return const StyledBox();
    final WorkColors c = WorkColors.of(context);
    final PageWindow window = PageWindow.of(context);
    final double size = !window.hovers || window.width <= WorkSize.narrow ? 44 : 28;
    return StyledBox(styles: const <BoxStyle>[
      _over
    ], children: <Widget>[
      StyledBox(
        id: 'npc-facing',
        semantics: BoxSemantics(role: BoxRole.slider, label: 'Facing', axis: Axis.horizontal, range: BoxRange(wrapDegrees(_yaw).roundToDouble(), min: -180, max: 180, text: '${wrapDegrees(_yaw).round()}°')),
        tabIndex: 0,
        drag: _drag(at),
        onKey: _key,
        onFocus: (bool inside) {
          if (!inside) widget.file.store.endStep();
        },
        styles: <BoxStyle>[
          _hit,
          BoxStyle(width: Length.px(size), height: Length.px(size), on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -4))]),
        ],
        moving: BoxStyle(left: Length.px(at.x - size / 2), top: Length.px(at.y - size / 2)),
        children: <Widget>[
          StyledBox(styles: <BoxStyle>[
            const BoxStyle(width: Length.px(14), height: Length.px(14), corners: BoxCorners.all(Length.px(7))),
            BoxStyle(background: c.accent, border: BoxLines.all(BoxLine(2, c.panel))),
          ]),
        ],
      ),
    ]);
  }
}
