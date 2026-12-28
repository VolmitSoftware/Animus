import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// One value of a [ValueChips].
final class ValueChip {
  const ValueChip(this.name, {this.leading, this.count, this.note, this.onOpen, this.onAll, this.allLabel, this.onRemove, this.wrong = false});

  final String name;

  /// Such as the face of an NPC.
  final Widget? leading;

  /// How many have it, when not everyone does.
  final int? count;
  final String? note;
  final VoidCallback? onOpen;

  /// Gives it to everyone, with what a person is told about that.
  final VoidCallback? onAll;
  final String? allLabel;
  final VoidCallback? onRemove;
  final bool wrong;
}

/// Short values side by side, each with a way to take it off, and the button
/// that adds one after them.
class ValueChips extends StatelessWidget {
  const ValueChips({required this.label, required this.chips, this.add, this.nothing, super.key});

  final String label;
  final List<ValueChip> chips;
  final Widget? add;

  /// Shown while there is none.
  final String? nothing;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(6), rowGap: Length.px(6), minWidth: Length.zero);
  static const BoxStyle _chip = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, minHeight: Length.px(26), minWidth: Length.zero, maxWidth: Length.percent(100), corners: BoxCorners.all(Length.px(4)), padding: Insets.only(left: Length.px(8)));
  static const BoxStyle _bare = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(8)));
  static const BoxStyle _leading = BoxStyle(shrink: 0, padding: Insets.only(right: Length.px(6)));
  static const BoxStyle _name = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero, padding: Insets.only(right: Length.px(4)));
  static const BoxStyle _opens = BoxStyle(cursor: BoxCursor.pointer, on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(44), minWidth: Length.px(44)))]);
  static const BoxStyle _count = BoxStyle(fontSize: Length.px(12), tabularFigures: true, padding: Insets.only(right: Length.px(4)));
  static const BoxStyle _list = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(6), rowGap: Length.px(6), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(styles: const <BoxStyle>[
      _line
    ], children: <Widget>[
      if (chips.isEmpty && nothing != null) StyledBox.text(nothing!, styles: <BoxStyle>[BoxStyle(color: c.muted)]),
      if (chips.isNotEmpty)
        StyledBox(semantics: BoxSemantics(role: BoxRole.list, label: label), styles: const <BoxStyle>[_list], children: <Widget>[for (final ValueChip each in chips) _draw(c, each)]),
      ?add,
    ]);
  }

  Widget _draw(WorkColors c, ValueChip chip) => StyledBox(
        key: ValueKey<String>(chip.name),
        semantics: const BoxSemantics(role: BoxRole.listItem),
        title: chip.note,
        styles: <BoxStyle>[
          _chip,
          if (chip.onRemove == null && chip.onAll == null) _bare,
          BoxStyle(background: c.inset, color: chip.wrong ? c.inkOf(WorkTone.warning) : c.ink),
        ],
        children: <Widget>[
          if (chip.leading case final Widget leading) StyledBox(styles: const <BoxStyle>[_leading], children: <Widget>[leading]),
          if (chip.onOpen case final VoidCallback open)
            StyledBox.text(chip.name, tag: BoxTag.button, onTap: open, title: 'Open ${chip.name}', styles: <BoxStyle>[_name, _opens, BoxStyle(on: <BoxOn>[BoxOn(BoxWhen.hovered, BoxStyle(color: c.link)), BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring)))])])
          else
            StyledBox.text(chip.name, tag: BoxTag.span, styles: const <BoxStyle>[_name]),
          if (chip.count case final int count) StyledBox.text('($count)', tag: BoxTag.span, styles: <BoxStyle>[_count, BoxStyle(color: c.muted)]),
          if (chip.onAll case final VoidCallback all) IconButton(icon: ArcaneIcon.plus(size: IconSize.sm), tooltip: chip.allLabel ?? 'Give ${chip.name} to all', size: ButtonSize.iconSm, onPressed: all),
          if (chip.onRemove case final VoidCallback remove) IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove ${chip.name}', size: ButtonSize.iconSm, onPressed: remove),
        ],
      );
}
