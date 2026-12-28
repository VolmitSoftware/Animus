import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../stage/stage_controller.dart';
import 'world_stage.dart' show StageSpot;

/// The places on a stage that take a press, as buttons for the keyboard, and a
/// ring around what is worked on. The pointer goes through to the stage. One
/// stop of the Tab key leads in, and the arrow keys go on.
class StageSpots extends StatefulWidget {
  const StageSpots(this.stage, {required this.id, required this.spots, this.rings, this.onPress, this.onLook, super.key});

  final StageController stage;

  /// A spot has `<id>-<its id>`.
  final String id;
  final List<StageSpot> Function() spots;

  /// What to ring, asked anew whenever the stage moves.
  final List<StageSpot> Function()? rings;

  /// Hears which one was pressed, and whether Shift was held.
  final void Function(String spot, {required bool shift})? onPress;

  /// Hears which one has the focus.
  final ValueChanged<String?>? onLook;

  @override
  State<StageSpots> createState() => _StageSpotsState();
}

class _StageSpotsState extends State<StageSpots> {
  /// A ring stands off what it is around.
  static const double _gap = 4;

  String? _at;
  bool _shift = false;

  static const BoxStyle _over = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.zero,
    right: Length.zero,
    bottom: Length.zero,
    left: Length.zero,
    overflowX: BoxOverflow.hidden,
    overflowY: BoxOverflow.hidden,
    layer: 2,
    catchesPointer: false,
  );
  static const BoxStyle _spot = BoxStyle(
    position: BoxPosition.absolute,
    padding: Insets.zero,
    background: Colors.transparent,
    corners: BoxCorners.all(Length.px(3)),
    catchesPointer: false,
  );

  @override
  void initState() => widget.stage.addListener(_follow);

  @override
  void didUpdateWidget(StageSpots oldWidget) {
    if (identical(oldWidget.stage, widget.stage)) return;
    oldWidget.stage.removeListener(_follow);
    widget.stage.addListener(_follow);
  }

  @override
  void dispose() => widget.stage.removeListener(_follow);

  void _follow() {
    if (mounted) setState(() {});
  }

  static final RegExp _odd = RegExp('[^A-Za-z0-9_-]+');

  String _idOf(StageSpot spot) => '${widget.id}-${spot.id.replaceAll(_odd, '-')}';

  bool _key(List<StageSpot> spots, int index, KeyPress press) {
    if (press.key == BoxKey.enter || press.key == BoxKey.space) _shift = press.shift;
    final int? next = switch (press.key) {
      BoxKey.arrowLeft || BoxKey.arrowUp => index - 1,
      BoxKey.arrowRight || BoxKey.arrowDown => index + 1,
      BoxKey.home => 0,
      BoxKey.end => spots.length - 1,
      _ => null,
    };
    if (next == null) return false;
    PageWindow.of(context).focus(_idOf(spots[next.clamp(0, spots.length - 1)]));
    return true;
  }

  void _press(StageSpot spot) {
    final bool shift = _shift;
    _shift = false;
    widget.onPress!(spot.id, shift: shift);
  }

  void _focus(StageSpot spot, {required bool inside}) {
    if (inside && _at != spot.id) setState(() => _at = spot.id);
    widget.onLook?.call(inside ? spot.id : null);
  }

  BoxStyle? _place(StageSpot spot) => switch (widget.stage.boxOf(spot.corners)) {
    (final double x, final double y, final double w, final double h) => BoxStyle(
      left: Length.px(x - _gap),
      top: Length.px(y - _gap),
      width: Length.px(w + _gap * 2),
      height: Length.px(h + _gap * 2),
    ),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final List<StageSpot> spots = widget.onPress == null ? const <StageSpot>[] : widget.spots();
    final String? entry = spots.any((StageSpot each) => each.id == _at) ? _at : spots.firstOrNull?.id;
    return StyledBox(
      styles: const <BoxStyle>[_over],
      children: <Widget>[
        for (final StageSpot ring in widget.rings?.call() ?? const <StageSpot>[])
          if (_place(ring) case final BoxStyle place)
            StyledBox(
              key: ValueKey<String>('ring ${ring.id}'),
              semantics: BoxSemantics.decoration,
              styles: <BoxStyle>[
                _spot,
                BoxStyle(border: BoxLines.all(BoxLine(2, c.accent))),
              ],
              moving: place,
            ),
        for (final (int index, StageSpot spot) in spots.indexed)
          if (_place(spot) case final BoxStyle place)
            StyledBox(
              key: ValueKey<String>(spot.id),
              id: _idOf(spot),
              tag: BoxTag.button,
              tabIndex: entry == spot.id ? 0 : -1,
              semantics: BoxSemantics(label: 'Press ${spot.label}'),
              onTap: () => _press(spot),
              onKey: (KeyPress press) => _key(spots, index, press),
              onFocus: (bool inside) => _focus(spot, inside: inside),
              styles: <BoxStyle>[
                _spot,
                BoxStyle(
                  outline: BoxLine.none,
                  on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(3, c.ring)))],
                ),
              ],
              moving: place,
            ),
      ],
    );
  }
}
