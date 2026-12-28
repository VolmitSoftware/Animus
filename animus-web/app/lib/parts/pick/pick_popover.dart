import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// Shows a list under the field that opened it, as wide as the field. In a
/// narrow window it is a sheet from the lower edge.
class PickPopover extends StatefulWidget {
  const PickPopover({required this.trigger, required this.field, required this.label, required this.builder, super.key});

  /// A button, which has the id [field].
  final Button trigger;
  final String field;
  final String label;
  final Widget Function(VoidCallback close) builder;

  @override
  State<PickPopover> createState() => _PickPopoverState();
}

class _PickPopoverState extends State<PickPopover> {
  /// The least width of a list, for a button that is as short as its name.
  static const double _least = 280;

  VoidCallback? _stop;
  bool _open = false;
  double _width = _least;

  @override
  void dispose() => _stop?.call();

  void _show(bool open) {
    if (!mounted || open == _open) return;
    final PageWindow window = PageWindow.of(context);
    _stop?.call();
    _stop = open
        ? window.onResize(() {
            if (mounted) setState(() {});
          })
        : null;
    setState(() {
      _open = open;
      if (open) _width = math.max(_least, window.areaOf(widget.field)?.width ?? 0);
    });
  }

  void _close() => _show(false);

  static const BoxStyle _place = BoxStyle(display: BoxDisplay.grid, minWidth: Length.zero);

  /// The insets of the panel, which the list brings itself.
  static const BoxStyle _edge = BoxStyle(margin: Insets.all(Length.px(-9)));

  @override
  Widget build(BuildContext context) {
    final double width = PageWindow.of(context).width;
    final bool sheet = width > 0 && width <= WorkSize.narrow;
    final FieldLook look = FieldLook(WorkColors.of(context));
    return StyledBox(
      styles: const <BoxStyle>[_place],
      children: <Widget>[
        ArcaneHoverCard(
          trigger: widget.trigger,
          triggerType: FloatingTrigger.click,
          position: FloatingPosition.bottomStart,
          showArrow: false,
          offset: 4,
          maxWidth: _width,
          isOpen: _open && !sheet,
          onOpenChange: _show,
          // The panel has a line of one pixel at each side.
          content: StyledBox(styles: <BoxStyle>[look.letters, _edge], moving: BoxStyle(width: Length.px(_width - 2)), children: <Widget>[if (_open && !sheet) widget.builder(_close)]),
        ),
        if (_open && sheet) ArcaneSheet.bottom(isOpen: true, title: widget.label, closeLabel: 'Close', onClose: _close, child: StyledBox(styles: const <BoxStyle>[_edge], children: <Widget>[widget.builder(_close)])),
      ],
    );
  }
}
