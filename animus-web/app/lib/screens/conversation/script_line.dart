import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../parts/form/json_field.dart' show FaultLine;

/// One row of a script with what stands under it: its problems and its
/// settings. It has a grip of its own, as a row can go to any other list of the
/// script.
class ScriptLine extends StatelessWidget {
  const ScriptLine({
    required this.id,
    required this.name,
    required this.child,
    required this.phone,
    this.lead,
    this.end = const <Widget>[],
    this.tools = const <Widget>[],
    this.menu = const <ArcaneMenuItem>[],
    this.drag,
    this.dragged = false,
    this.problems = const <(String, WorkTone)>[],
    this.lit,
    this.below = const <Widget>[],
    this.onKey,
    this.onLeave,
    super.key,
  });

  /// The id on the page. What takes the focus has the same one with `-field`.
  final String id;

  /// What a screen reader calls it.
  final String name;
  final Widget child;

  /// There is no room for grips. The menu moves a row as well.
  final bool phone;

  /// Such as `If`, or the letter of an answer.
  final Widget? lead;

  /// Short facts that always show.
  final List<Widget> end;

  /// Shown while somebody is at the row.
  final List<Widget> tools;
  final List<ArcaneMenuItem> menu;
  final BoxDrag? drag;
  final bool dragged;
  final List<(String, WorkTone)> problems;

  /// Shines once for each new value.
  final Object? lit;

  /// The settings of the row, while they are open.
  final List<Widget> below;

  /// Keys of a row whose [child] is no text.
  final KeyHandler? onKey;

  /// The focus goes from the row and its settings to somewhere else.
  final VoidCallback? onLeave;

  static const String _group = 'script-row';
  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);
  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, minWidth: Length.zero);
  static const BoxStyle _dimmed = BoxStyle(opacity: .45);
  static const BoxStyle _grow = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero);
  static const BoxStyle _here = BoxStyle(opacity: 1);
  static const BoxStyle _grip = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    shrink: 0,
    width: Length.px(16),
    height: Length.px(28),
    opacity: 0,
    cursor: BoxCursor.grab,
    touchPanning: TouchPanning.none,
    textPicking: TextPicking.none,
    on: <BoxOn>[
      BoxOn(BoxWhen.around(_group, BoxState.hovered), _here),
      BoxOn(BoxWhen.around(_group, BoxState.focusWithin), _here),
      BoxOn(BoxWhen.coarsePointer, BoxStyle(opacity: 1, width: Length.px(32), height: Length.px(44))),
    ],
  );
  static const BoxStyle _lines = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(2));
  static const BoxStyle _wide = BoxStyle(padding: Insets.only(left: Length.px(23), bottom: Length.px(4)));
  static const BoxStyle _tight = BoxStyle(padding: Insets.only(left: Length.px(7), bottom: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox(
          id: id,
          onKey: onKey,
          onFocus: (bool inside) {
            if (!inside) onLeave?.call();
          },
          styles: <BoxStyle>[
            _column,
            if (dragged) _dimmed,
          ],
          children: <Widget>[
            StyledBox(groups: const <String>[
              _group
            ], styles: const <BoxStyle>[
              _row
            ], children: <Widget>[
              if (!phone)
                StyledBox(
                  drag: drag,
                  title: drag == null ? null : 'Drag to move',
                  styles: const <BoxStyle>[_grip],
                  children: <Widget>[if (drag != null) Icon.catalogue(ArcaneIcon.gripVertical, size: IconSize.xs, tint: WorkColors.of(context).muted)],
                ),
              StyledBox(styles: const <BoxStyle>[
                _grow
              ], children: <Widget>[
                WorkRow(id: '$id-line', name: name, leading: lead, field: child, marks: end, tools: tools, menu: menu, lit: lit),
              ]),
            ]),
            if (problems.isNotEmpty)
              StyledBox(styles: <BoxStyle>[
                _lines,
                phone ? _tight : _wide,
              ], children: <Widget>[for (final (String words, WorkTone tone) in problems) FaultLine(words, tone: tone)]),
            ...below,
          ]);
}

/// The button that ends a list of rows, under the words of the rows.
class ScriptAdd extends StatelessWidget {
  const ScriptAdd({required this.phone, required this.child, this.id, super.key});

  final bool phone;
  final Widget child;
  final String? id;

  static const BoxStyle _tight = BoxStyle(padding: Insets.only(left: Length.px(8), top: Length.px(4), bottom: Length.px(4)));
  static const BoxStyle _wide = BoxStyle(
    padding: Insets.only(left: Length.px(24), top: Length.px(4), bottom: Length.px(4)),
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(padding: Insets.only(left: Length.px(40), top: Length.px(4), bottom: Length.px(4))))],
  );

  @override
  Widget build(BuildContext context) => StyledBox(id: id, styles: <BoxStyle>[phone ? _tight : _wide], children: <Widget>[child]);
}

/// The word before a row that is not said: If, Do, Go to.
class ScriptWord extends StatelessWidget {
  const ScriptWord(this.word, {this.narrow = false, super.key});

  final String word;

  /// For the letter of an answer.
  final bool narrow;

  static const BoxStyle _word = BoxStyle(
    shrink: 0,
    minWidth: Length.px(28),
    minHeight: Length.px(28),
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    padding: Insets.only(left: Length.px(7)),
    weight: 600,
    whiteSpace: WhiteSpace.nowrap,
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(44)))],
  );
  static const BoxStyle _letter = BoxStyle(minWidth: Length.px(18), weight: 400, padding: Insets.only(left: Length.px(5)));

  @override
  Widget build(BuildContext context) => StyledBox.text(word, tag: BoxTag.span, styles: <BoxStyle>[_word, if (narrow) _letter, BoxStyle(color: WorkColors.of(context).muted)]);
}

/// The words of a row that opens its settings.
class ScriptPress extends StatelessWidget {
  const ScriptPress(this.words, {required this.id, required this.open, required this.onTap, this.name, this.quiet = false, super.key});

  final String words, id;
  final String? name;
  final bool open;
  final VoidCallback onTap;

  /// A short fact at the end of a row.
  final bool quiet;

  static const BoxStyle _press = BoxStyle(
    display: BoxDisplay.block,
    minWidth: Length.zero,
    minHeight: Length.px(28),
    leading: 18 / 13,
    padding: Insets.symmetric(horizontal: Length.px(7), vertical: Length.px(5)),
    corners: BoxCorners.all(Length.px(4)),
    textAlign: TextAlign.start,
    cursor: BoxCursor.pointer,
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(44), padding: Insets.symmetric(vertical: Length.px(13))))],
  );
  static const BoxStyle _fact = BoxStyle(fontSize: Length.px(12), whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, maxWidth: Length.percent(55));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox.text(
      words,
      id: id,
      tag: BoxTag.button,
      onTap: onTap,
      semantics: BoxSemantics(expanded: open, label: name == null ? null : '$name, $words'),
      styles: <BoxStyle>[
        _press,
        quiet ? _fact : const BoxStyle(width: Length.full),
        BoxStyle(color: quiet ? c.muted : c.ink, on: <BoxOn>[
          BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover, color: c.ink)),
          BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring))),
        ]),
      ],
    );
  }
}
