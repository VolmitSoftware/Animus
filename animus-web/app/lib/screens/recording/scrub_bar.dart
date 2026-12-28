import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// A line through time with a grip on it. A press jumps, a drag scrubs. The
/// part from [from] to [to] stands out while something is outside of it.
class ScrubBar extends StatefulWidget {
  const ScrubBar({required this.id, required this.value, required this.max, required this.from, required this.to, required this.says, required this.onChanged, required this.onKey, super.key});

  final String id;
  final double value, max, from, to;

  /// The place in words, for a screen reader.
  final String says;
  final ValueChanged<double> onChanged;
  final KeyHandler onKey;

  @override
  State<ScrubBar> createState() => _ScrubBarState();
}

class _ScrubBarState extends State<ScrubBar> {
  /// Half of the grip, which stays inside of the bar at both ends.
  static const double _half = 7;

  void _to(PointerSpot spot) {
    final BoxArea? box = PageWindow.of(context).areaOf(widget.id);
    if (box == null || box.width <= _half * 2) return;
    widget.onChanged(((spot.x - box.left - _half) / (box.width - _half * 2)).clamp(0, 1) * widget.max);
  }

  late final BoxDrag _drag = BoxDrag(slack: 0, along: Axis.horizontal, onPress: _to, onMove: _to);

  static const BoxStyle _bar = BoxStyle(
    position: BoxPosition.relative,
    height: Length.px(WorkSize.row),
    grow: 1,
    basis: Length.px(160),
    minWidth: Length.zero,
    cursor: BoxCursor.pointer,
    touchPanning: TouchPanning.vertical,
    corners: BoxCorners.all(Length.px(6)),
    textPicking: TextPicking.none,
  );
  static const BoxStyle _inside = BoxStyle(position: BoxPosition.absolute, left: Length.px(_half), right: Length.px(_half), top: Length.zero, bottom: Length.zero, catchesPointer: false);
  static const BoxStyle _track = BoxStyle(position: BoxPosition.absolute, left: Length.zero, right: Length.zero, top: Length.px(12), height: Length.px(4), corners: BoxCorners.all(Length.px(2)));
  static const BoxStyle _part = BoxStyle(position: BoxPosition.absolute, top: Length.px(12), height: Length.px(4));
  static const BoxStyle _end = BoxStyle(position: BoxPosition.absolute, top: Length.px(6), width: Length.px(2), height: Length.px(16), margin: Insets.only(left: Length.px(-1)));
  static const BoxStyle _grip = BoxStyle(position: BoxPosition.absolute, top: Length.px(8), width: Length.px(12), height: Length.px(12), margin: Insets.only(left: Length.px(-6)), corners: BoxCorners.all(Length.px(6)));

  /// How far along the bar a tick is, in percent.
  double _at(double tick) => widget.max <= 0 ? 0 : tick / widget.max * 100;

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final bool cut = widget.from > 0 || widget.to < widget.max;
    final Color line = c.muted.withOpacity(.4);
    return StyledBox(
      id: widget.id,
      tabIndex: 0,
      semantics: BoxSemantics(role: BoxRole.slider, label: 'Scrub', axis: Axis.horizontal, range: BoxRange(widget.value.roundToDouble(), max: widget.max <= 0 ? 1 : widget.max, text: widget.says)),
      drag: _drag,
      onKey: widget.onKey,
      styles: <BoxStyle>[
        _bar,
        BoxStyle(on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring)))]),
      ],
      children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _inside
        ], children: <Widget>[
          StyledBox(styles: <BoxStyle>[_track, BoxStyle(background: cut ? line.withOpacity(.25) : line)]),
          if (cut) ...<Widget>[
            StyledBox(styles: <BoxStyle>[_part, BoxStyle(background: c.link)], moving: BoxStyle(left: Length.percent(_at(widget.from)), right: Length.percent(100 - _at(widget.to)))),
            for (final double end in <double>[widget.from, widget.to]) StyledBox(styles: <BoxStyle>[_end, BoxStyle(background: c.link)], moving: BoxStyle(left: Length.percent(_at(end)))),
          ],
          StyledBox(styles: <BoxStyle>[_grip, BoxStyle(background: c.ink, border: BoxLines.all(BoxLine(2, c.panel)))], moving: BoxStyle(left: Length.percent(_at(widget.value)))),
        ]),
      ],
    );
  }
}
