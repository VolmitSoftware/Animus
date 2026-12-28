import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../firm.dart';

/// A row of a listbox. The focus stays at one place, such as the line to
/// search, and the keys move the active row, which a screen reader reads.
class OptionRow extends StatelessWidget {
  const OptionRow({required this.id, required this.name, required this.onTap, this.note, this.leading, this.marks = const <Widget>[], this.chosen, this.active = false, this.disabled = false, super.key});

  final String id;
  final String name;
  final VoidCallback onTap;

  /// A second line.
  final String? note;
  final Widget? leading;

  /// What stands at the end of the row.
  final List<Widget> marks;

  /// Whether the field has this value now, or null in a list without a value.
  final bool? chosen;

  /// Whether Enter takes this row.
  final bool active;
  final bool disabled;

  static const BoxStyle _row = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    columnGap: Length.px(7),
    shrink: 0,
    minHeight: Length.px(WorkSize.row),
    padding: Insets.symmetric(horizontal: Length.px(7), vertical: Length.px(3)),
    corners: BoxCorners.all(Length.px(2)),
    cursor: BoxCursor.pointer,
    textPicking: TextPicking.none,
    fontSize: Length.px(13),
    on: <BoxOn>[
      BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(FieldStyles.touchHeight))),
      // The grounds are gone there.
      BoxOn(BoxWhen.all(<BoxWhen>[BoxWhen.forcedColors, BoxWhen.selected]), BoxStyle(outline: BoxLine(2, TextInk()), outlineGap: -2)),
    ],
  );
  static const BoxStyle _off = BoxStyle(opacity: .55, cursor: BoxCursor.normal);
  static const BoxStyle _texts = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero);
  static const BoxStyle _name = BoxStyle(display: BoxDisplay.block, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);
  static const BoxStyle _note = BoxStyle(fontSize: Length.px(12));

  // A host writes a rule for each new style object.
  static final Expando<BoxStyle> _marks = Expando<BoxStyle>();
  static BoxStyle _marked(WorkColors c) => _marks[c] ??= BoxStyle(background: c.hover, color: c.ink, outline: BoxLine(1, c.ring), outlineGap: -1);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final FieldLook look = FieldLook(c);
    return StyledBox(
      id: id,
      semantics: BoxSemantics(role: BoxRole.option, selected: chosen ?? active, disabled: disabled),
      onTap: onTap,
      styles: <BoxStyle>[_row, if (disabled) _off else if (chosen ?? false) look.chosen else look.hovered, if (active) _marked(c)],
      children: <Widget>[
        if (leading case final Widget leading) Firm(leading),
        StyledBox(styles: const <BoxStyle>[_texts], children: <Widget>[
          StyledBox.text(name, title: name, styles: const <BoxStyle>[_name], reading: BoxReading.ofText),
          if (note case final String note) StyledBox.text(note, styles: <BoxStyle>[_note, look.muted]),
        ]),
        ...marks,
        if (chosen ?? false) ArcaneIcon.check(size: IconSize.sm),
      ],
    );
  }
}
