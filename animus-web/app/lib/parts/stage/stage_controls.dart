import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// Settings of the picture under a stage, one row each. They belong to the
/// page and not to the file.
class StageControls extends StatelessWidget {
  const StageControls(this.children, {super.key});

  final List<Widget> children;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(6), shrink: 0, padding: Insets.all(Length.px(8)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: <BoxStyle>[
        _box,
        BoxStyle(border: BoxLines.only(top: BoxLine(1, WorkColors.of(context).divider)))
      ], children: children);
}

/// One of [StageControls]: its name, the control, and buttons that belong to
/// it.
class StageControl extends StatelessWidget {
  const StageControl(this.label, {required this.control, this.end = const <Widget>[], super.key});

  final String label;
  final Widget control;
  final List<Widget> end;

  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(8), minWidth: Length.zero);
  static const BoxStyle _label = BoxStyle(width: Length.px(72), shrink: 0, fontSize: Length.px(12));
  static const BoxStyle _grow = BoxStyle(display: BoxDisplay.grid, grow: 1, basis: Length.zero, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _row
      ], children: <Widget>[
        StyledBox.text(label, styles: <BoxStyle>[_label, BoxStyle(color: WorkColors.of(context).muted)]),
        StyledBox(styles: const <BoxStyle>[_grow], children: <Widget>[control]),
        ...end,
      ]);
}
