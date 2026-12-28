import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/rig_view.dart' show trimmedNumber;
import 'timeline_scale.dart';

String laneLineId(String lane) => 'rig-line-$lane';
String keyMarkId(int track, int key) => 'rig-key-$track-$key';
String eventMarkId(int event) => 'rig-event-$event';

/// A keyframe or an event on its lane. It drags along the ticks, and the
/// arrow keys move it.
class TimelineMark extends StatefulWidget {
  const TimelineMark({
    required this.id,
    required this.line,
    required this.label,
    required this.tick,
    required this.span,
    required this.snap,
    required this.picked,
    required this.large,
    required this.window,
    required this.onPick,
    required this.onDrop,
    required this.onStep,
    required this.onRemove,
    required this.onPlay,
    required this.onLeave,
    this.aside = 0,
    this.round = false,
    super.key,
  });

  final String id;

  /// The id of the line it moves on, whose width is [span] ticks.
  final String line;
  final String label;
  final double tick, span, snap;
  final bool picked;

  /// For a finger.
  final bool large;
  final PageWindow window;

  /// Pixels to the right of its place.
  final double aside;

  /// An event is round, and a keyframe a diamond.
  final bool round;
  final VoidCallback onPick, onRemove, onPlay, onLeave;

  /// False when it cannot go there.
  final bool Function(double tick) onDrop;

  /// Moves it by one step and answers the id that it then has, or null when
  /// it stays.
  final String? Function(int way, {required bool fine}) onStep;

  @override
  State<TimelineMark> createState() => _TimelineMarkState();
}

class _TimelineMarkState extends State<TimelineMark> {
  /// Where a drag has it.
  double? _at;
  double _from = 0;
  bool _held = false;

  @override
  void didUpdateWidget(TimelineMark oldWidget) {
    if (widget.tick != oldWidget.tick) _at = null;
  }

  void _move(PointerSpot spot) {
    if (!spot.drags) return;
    final BoxArea? line = widget.window.areaOf(widget.line);
    if (line == null || line.width <= 0) return;
    final double at = widget.tick + (spot.x - _from) / line.width * widget.span;
    final double next = ((at / widget.snap).roundToDouble() * widget.snap).clamp(0, widget.span).toDouble();
    if (next != _at) setState(() => _at = next);
  }

  void _press(PointerSpot spot) {
    _from = spot.x;
    setState(() => _held = true);
  }

  void _release(PointerSpot? spot) {
    setState(() => _held = false);
    final double? at = _at;
    if (at == null) return;
    // It stays where it was dropped until the file has it there.
    if (spot == null || at == widget.tick || !widget.onDrop(at)) setState(() => _at = null);
  }

  bool _key(KeyPress press) {
    if (press.control || press.meta || press.alt) return false;
    switch (press.key) {
      case BoxKey.delete || BoxKey.backspace:
        widget.onRemove();
      case BoxKey.space:
        widget.onPlay();
      case BoxKey.arrowLeft || BoxKey.arrowRight:
        final String? id = widget.onStep(press.key == BoxKey.arrowRight ? 1 : -1, fine: press.shift);
        // Past another one it has the place of that one.
        if (id != null && id != widget.id) widget.window.afterBuild(() => widget.window.focus(id));
      default:
        return false;
    }
    return true;
  }

  static const BoxStyle _hit = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.zero,
    bottom: Length.zero,
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    cursor: BoxCursor.pointer,
    outline: BoxLine.none,
    touchPanning: TouchPanning.vertical,
  );
  static const BoxStyle _diamond = BoxStyle(width: Length.px(10), height: Length.px(10), corners: BoxCorners.all(Length.px(2)), transform: <BoxTransform>[Turn(45)]);
  static const BoxStyle _circle = BoxStyle(width: Length.px(11), height: Length.px(11), corners: BoxCorners.round);
  static const BoxStyle _says = BoxStyle(position: BoxPosition.absolute, bottom: Length.percent(100), left: Length.percent(50), transform: <BoxTransform>[Shift(x: Length.percent(-50))], padding: Insets.symmetric(horizontal: Length.px(5), vertical: Length.px(1)), corners: BoxCorners.all(Length.px(4)), fontSize: Length.px(11), tabularFigures: true, whiteSpace: WhiteSpace.nowrap);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final double tick = _at ?? widget.tick, wide = widget.large ? 32 : 20;
    final bool picked = widget.picked;
    return StyledBox(
      id: widget.id,
      semantics: BoxSemantics(role: BoxRole.button, label: widget.label, pressed: picked),
      title: widget.label,
      tabIndex: 0,
      onTap: widget.onPick,
      onKey: _key,
      onFocus: (bool inside) {
        if (!inside) widget.onLeave();
      },
      drag: BoxDrag(slack: 3, along: Axis.horizontal, onPress: _press, onMove: _move, onRelease: _release),
      styles: <BoxStyle>[
        _hit,
        BoxStyle(
          width: Length.px(wide),
          margin: Insets.only(left: Length.px(widget.aside - wide / 2)),
          layer: _held || _at != null ? 4 : (picked ? 2 : 1),
          on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -4, corners: const BoxCorners.all(Length.px(6))))],
        ),
      ],
      moving: BoxStyle(left: Length.percent(placeOf(tick, widget.span))),
      children: <Widget>[
        StyledBox(
          semantics: BoxSemantics.decoration,
          styles: <BoxStyle>[
            widget.round ? _circle : _diamond,
            BoxStyle(background: picked ? c.accent : c.editor, border: BoxLines.all(BoxLine(picked ? 3 : 2, picked ? c.accent : c.ink))),
          ],
        ),
        if (_at != null) StyledBox.text(trimmedNumber(tick), semantics: BoxSemantics.decoration, styles: <BoxStyle>[_says, BoxStyle(background: c.panel, color: c.ink, border: BoxLines.all(BoxLine(1, c.border)))]),
      ],
    );
  }
}
