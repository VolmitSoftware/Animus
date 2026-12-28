import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';
import 'package:block_stage/block_stage.dart' show ScreenPoint;

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_display.dart' show shownNumber;
import '../../logic/npc/npc_ranges.dart';
import '../../model/document_kind.dart';
import '../../parts/form/setting_row.dart' show changeStep;
import 'npc_figure.dart';

/// A handle with its number on each ring around an NPC, to drag the ring.
class RangeHandles extends StatefulWidget {
  const RangeHandles(this.file, this.figure, {super.key});

  final FileContext file;
  final NpcFigure figure;

  @override
  State<RangeHandles> createState() => _RangeHandlesState();
}

class _RangeHandlesState extends State<RangeHandles> {
  /// The ring that the pointer holds, where the pointer took it, and where its
  /// handle was then.
  (String, PointerSpot, ScreenPoint)? _held;

  /// Where on its ring each handle was put last.
  final Map<String, double> _put = <String, double>{};

  /// Around the figure from where the view looks at it, the first free one.
  /// A narrow picture has only a little of a ring.
  static final List<double> _turns = <double>[
    for (final double each in const <double>[28, 50, 75, 105, 135, 160]) ...<double>[each, -each],
    for (double each = 176; each > 0; each -= 4) ...<double>[each, -each],
  ];

  /// Pixels that a handle with its words takes.
  static const double _edge = 24, _wide = 150, _high = 30;

  @override
  void initState() => _watch(widget.figure);

  @override
  void didUpdateWidget(RangeHandles oldWidget) {
    if (identical(oldWidget.figure, widget.figure)) return;
    _leave(oldWidget.figure);
    _watch(widget.figure);
  }

  @override
  void dispose() => _leave(widget.figure);

  void _watch(NpcFigure figure) => figure.stage.addListener(_follow);
  void _leave(NpcFigure figure) => figure.stage.removeListener(_follow);

  void _follow() {
    if (mounted) setState(() {});
  }

  /// Where the file has it: a trait group has its values one level deeper.
  String _path(NpcRange range) => widget.file.kind == DocumentKind.group ? '\$.values${range.path.substring(1)}' : range.path;

  /// Whether the file has the block of the setting. One that a trait group
  /// gives is changed there.
  bool _own(NpcRange range) {
    final String path = _path(range);
    return widget.file.latest.at(path.substring(0, path.lastIndexOf('.'))) is JsonMap;
  }

  void _set(NpcRange range, double blocks) {
    final String path = _path(range);
    if (blocks != range.blocks) widget.file.latest.edit(path, jsonNumber(blocks), step: changeStep(range.label), coalesce: path);
  }

  void _done() {
    _held = null;
    widget.file.store.endStep();
  }

  BoxDrag _drag(NpcRange range, ScreenPoint at) => BoxDrag(
    slack: 2,
    onPress: (PointerSpot spot) => _held = (range.path, spot, at),
    onMove: (PointerSpot spot) {
      final (String, PointerSpot, ScreenPoint)? held = _held;
      if (held == null || !spot.drags) return;
      _set(range, range.settled(widget.figure.blocksAt(held.$3.x + spot.x - held.$2.x, held.$3.y + spot.y - held.$2.y)));
    },
    onRelease: (PointerSpot? _) => _done(),
  );

  bool _key(NpcRange range, KeyPress press) {
    if (press.control || press.meta || press.alt) return false;
    final double by = press.shift ? .5 : 1;
    switch (press.key) {
      case BoxKey.arrowRight || BoxKey.arrowUp:
        _set(range, range.settled(range.blocks + by));
      case BoxKey.arrowLeft || BoxKey.arrowDown:
        _set(range, range.settled(range.blocks - by));
      default:
        return false;
    }
    return true;
  }

  /// A place in the picture for each ring, apart from each other.
  Map<NpcRange, ScreenPoint> _places() {
    final NpcFigure figure = widget.figure;
    final double width = figure.stage.widthPx, height = figure.stage.heightPx, yaw = figure.stage.camera.eye.yaw;
    final Map<NpcRange, ScreenPoint> places = <NpcRange, ScreenPoint>{};
    if (width <= 0) return places;
    for (final NpcRange each in figure.ranges) {
      final bool held = _held?.$1 == each.path;
      for (final double turn in held ? <double>[_put[each.path]!] : _turns) {
        final ScreenPoint? at = figure.stage.locate(figure.ringAt(yaw + turn, each.blocks));
        if (held && at != null) {
          places[each] = at;
          break;
        }
        if (at == null || at.x < _edge || at.x > width - _edge || at.y < _edge || at.y > height - _edge) continue;
        if (places.values.any((ScreenPoint other) => (other.x - at.x).abs() < _wide && (other.y - at.y).abs() < _high)) continue;
        places[each] = at;
        _put[each.path] = turn;
        break;
      }
    }
    return places;
  }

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
  static const BoxStyle _hit = BoxStyle(
    position: BoxPosition.absolute,
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    corners: BoxCorners.all(Length.px(22)),
    outline: BoxLine.none,
    touchPanning: TouchPanning.none,
    catchesPointer: true,
    textPicking: TextPicking.none,
  );
  static const BoxStyle _words = BoxStyle(
    position: BoxPosition.absolute,
    padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(2)),
    corners: BoxCorners.all(Length.px(4)),
    fontSize: Length.px(12),
    whiteSpace: WhiteSpace.nowrap,
  );

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final PageWindow window = PageWindow.of(context);
    final double size = !window.hovers || window.width <= WorkSize.narrow ? 44 : 28, wide = widget.figure.stage.widthPx;
    return StyledBox(
      styles: const <BoxStyle>[_over],
      children: <Widget>[for (final MapEntry<NpcRange, ScreenPoint> each in _places().entries) ..._handle(each.key, each.value, c, size, wide)],
    );
  }

  List<Widget> _handle(NpcRange range, ScreenPoint at, WorkColors c, double size, double wide) {
    final bool own = _own(range), left = at.x > wide - _RangeHandlesState._wide;
    final String blocks = shownNumber(range.blocks, digits: 1);
    return <Widget>[
      if (own)
        StyledBox(
          id: 'npc-${range.label.toLowerCase().replaceAll(' ', '-')}',
          key: ValueKey<String>(range.label),
          semantics: BoxSemantics(
            role: BoxRole.slider,
            label: range.label,
            axis: Axis.horizontal,
            range: BoxRange(range.blocks, min: range.least, max: range.most, text: '$blocks blocks'),
          ),
          tabIndex: 0,
          drag: _drag(range, at),
          onKey: (KeyPress press) => _key(range, press),
          onFocus: (bool inside) {
            if (!inside) widget.file.store.endStep();
          },
          styles: <BoxStyle>[
            _hit,
            BoxStyle(
              width: Length.px(size),
              height: Length.px(size),
              cursor: BoxCursor.grab,
              on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -4))],
            ),
          ],
          moving: BoxStyle(left: Length.px(at.x - size / 2), top: Length.px(at.y - size / 2)),
          children: <Widget>[
            StyledBox(
              styles: <BoxStyle>[
                const BoxStyle(width: Length.px(14), height: Length.px(14), corners: BoxCorners.all(Length.px(7))),
                BoxStyle(background: c.accent, border: BoxLines.all(BoxLine(2, c.panel))),
              ],
            ),
          ],
        ),
      StyledBox(
        key: ValueKey<String>('${range.label} words'),
        styles: <BoxStyle>[
          _words,
          BoxStyle(color: c.ink, background: c.panel),
        ],
        moving: BoxStyle(left: left ? null : Length.px(at.x + 14), right: left ? Length.px(wide - at.x + 14) : null, top: Length.px(at.y - 10)),
        children: <Widget>[StyledBox.text('${range.label} $blocks')],
      ),
    ];
  }
}
