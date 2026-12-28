import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// A place that a dragged row can go to: over or under the box [box].
final class ScriptGap {
  const ScriptGap(this.box, this.drop, {this.after = false});

  final String box;
  final bool after;
  final VoidCallback drop;
}

/// The row that a pointer holds, and the place where it would land.
final class ScriptDrag {
  ScriptDrag(this._window, this._refresh);

  /// The id of the box around the whole script.
  static const String area = 'script';

  final PageWindow _window;

  /// Draws the rows again, as the held one shows weaker.
  final VoidCallback _refresh;

  String? held;
  List<ScriptGap> _gaps = const <ScriptGap>[];
  ScriptGap? _gap;
  PointerSpot? _spot;
  Duration? _last;
  List<VoidCallback> _stops = const <VoidCallback>[];
  VoidCallback? _line;

  /// Where the line of the landing is in [area], from its left and its top.
  (double, double)? get landing => _landing;
  (double, double)? _landing;

  /// The way of a pointer on the grip of [row]. [gaps] is asked once it moves.
  BoxDrag of(String row, List<ScriptGap> Function() gaps) => BoxDrag(
        slack: 3,
        onMove: (PointerSpot spot) {
          if (!spot.drags) return;
          if (held == null) _begin(row, gaps());
          if (held != row) return;
          _spot = spot;
          _aim();
        },
        onRelease: (PointerSpot? spot) {
          if (held == row) _finish(drops: spot != null);
        },
      );

  void _begin(String row, List<ScriptGap> gaps) {
    held = row;
    _gaps = gaps;
    _last = null;
    _stops = <VoidCallback>[_window.everyFrame(_scroll), _window.onKey(_key)];
    _refresh();
  }

  bool _key(KeyPress press) {
    if (press.key != BoxKey.escape || held == null) return false;
    _finish(drops: false);
    return true;
  }

  void _finish({required bool drops}) {
    final ScriptGap? gap = _gap;
    dispose();
    _refresh();
    if (drops) gap?.drop();
  }

  void dispose() {
    for (final VoidCallback stop in _stops) {
      stop();
    }
    _stops = const <VoidCallback>[];
    held = null;
    _gap = null;
    _show(null);
  }

  /// The nearest gap over or under the pointer. Of two at one height it is the
  /// deeper one, unless the pointer is left of it.
  void _aim() {
    final PointerSpot spot = _spot!;
    final BoxArea? around = _window.areaOf(area);
    if (around == null) return;
    ScriptGap? best;
    (double, double)? line;
    double score = double.infinity;
    for (final ScriptGap gap in _gaps) {
      final BoxArea? box = _window.areaOf(gap.box);
      if (box == null) continue;
      final double y = gap.after ? box.bottom : box.top;
      final double off = (y - spot.y).abs() + math.max(0, box.left - spot.x - 12) - box.left / 1000;
      if (off >= score) continue;
      score = off;
      best = gap;
      line = (box.left - around.left, y - around.top);
    }
    final bool outside = spot.x < around.left - 80 || spot.x > around.right + 80;
    _gap = outside ? null : best;
    _show(outside ? null : line);
  }

  void _show((double, double)? line) {
    if (line == _landing) return;
    _landing = line;
    _line?.call();
  }

  static const double _edge = 36, _fastest = 1100;

  /// Scrolls while the pointer is at the upper or the lower edge.
  void _scroll(Duration time) {
    final double seconds = _last == null ? 0 : math.min((time - _last!).inMicroseconds / 1e6, .05);
    _last = time;
    final PointerSpot? spot = _spot;
    if (spot == null) return;
    final PageScroll scroll = _window.scrollAround(area);
    final double above = scroll.area.top + _edge - spot.y, below = spot.y - scroll.area.bottom + _edge;
    final double push = above > 0 ? -above : math.max(below, 0);
    if (push == 0) return;
    final double to = (scroll.y + (push / _edge).clamp(-1, 1) * _fastest * seconds).clamp(0, scroll.maxY);
    if ((to - scroll.y).abs() < .5) return;
    scroll.moveTo(y: to);
    _aim();
  }
}

/// The line that shows where a dragged row lands.
class ScriptLanding extends StatefulWidget {
  const ScriptLanding(this.drag, {super.key});

  final ScriptDrag drag;

  @override
  State<ScriptLanding> createState() => _ScriptLandingState();
}

class _ScriptLandingState extends State<ScriptLanding> {
  @override
  void initState() => widget.drag._line = () {
        if (mounted) setState(() {});
      };

  @override
  void dispose() => widget.drag._line = null;

  static const BoxStyle _line = BoxStyle(position: BoxPosition.absolute, right: Length.zero, height: Length.zero, layer: 2, catchesPointer: false);

  @override
  Widget build(BuildContext context) => switch (widget.drag.landing) {
        (final double left, final double top) => StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[
            _line,
            BoxStyle(border: BoxLines.only(top: BoxLine(2, WorkColors.of(context).accent))),
          ], moving: BoxStyle(left: Length.px(left), top: Length.px(top - 1))),
        null => const StyledBox(semantics: BoxSemantics.decoration),
      };
}
