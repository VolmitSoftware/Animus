import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/json_merge.dart' show MergeSide;
import '../../logic/plural.dart';
import '../../parts/mono.dart';
import 'compare_words.dart';

/// Fields of a file, yours and the server's value side by side, or one under
/// the other where the page is narrow.
class CompareTable extends StatefulWidget {
  const CompareTable({required this.label, required this.fields, this.server = 'Server', this.onChoose, this.disabled = false, this.code = false, super.key});

  final String label;
  final List<CompareField> fields;

  /// The heading of the second value.
  final String server;
  final void Function(CompareField field, MergeSide side)? onChoose;
  final bool disabled;

  /// Paths and raw values.
  final bool code;

  @override
  State<CompareTable> createState() => _CompareTableState();
}

class _CompareTableState extends State<CompareTable> {
  static const int _most = 80;
  static const String _container = 'compare-table';
  static const BoxWhen _narrow = BoxWhen.boxAtMost(Length.px(520), container: _container);
  static const BoxStyle _table = BoxStyle(container: _container, minWidth: Length.zero, padding: Insets.symmetric(horizontal: Length.px(8)));
  static const BoxStyle _row = BoxStyle(
    display: BoxDisplay.grid,
    columns: <Track>[Track.share(2, min: Length.px(110)), Track.share(3), Track.share(3)],
    columnGap: Length.px(12),
    rowGap: Length.px(6),
    padding: Insets.symmetric(vertical: Length.px(8), horizontal: Length.px(8)),
    on: <BoxOn>[BoxOn(_narrow, BoxStyle(columns: Track.one, rowGap: Length.px(4)))],
  );
  static const BoxStyle _head = BoxStyle(fontSize: Length.px(12), padding: Insets.symmetric(vertical: Length.px(4), horizontal: Length.px(8)), on: <BoxOn>[BoxOn(_narrow, BoxStyle(display: BoxDisplay.none))]);
  static const BoxStyle _label = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.anywhere, weight: 500);
  static const BoxStyle _value = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.anywhere, whiteSpace: WhiteSpace.preWrap);
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, columnGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _check = BoxStyle(display: BoxDisplay.inlineFlex, shrink: 0, margin: Insets.only(top: Length.px(1)));
  static const BoxStyle _side = BoxStyle(display: BoxDisplay.none, fontSize: Length.px(12), on: <BoxOn>[BoxOn(_narrow, BoxStyle(display: BoxDisplay.block))]);

  /// Two values to press, in the columns of the values that are only read:
  /// the words of both stand on one line.
  static const BoxStyle _sides = BoxStyle(
    column: GridSpan.at(2, 2),
    display: BoxDisplay.grid,
    columns: <Track>[Track.share(1), Track.share(1)],
    columnGap: Length.px(12),
    rowGap: Length.px(4),
    minWidth: Length.zero,
    on: <BoxOn>[BoxOn(_narrow, BoxStyle(column: GridSpan.at(1), columns: Track.one))],
  );
  static const BoxStyle _press = BoxStyle(
    minWidth: Length.zero,
    minHeight: Length.px(28),
    margin: Insets.symmetric(horizontal: Length.px(-9), vertical: Length.px(-5)),
    padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)),
    corners: BoxCorners.all(Length.px(4)),
    textAlign: TextAlign.start,
    cursor: BoxCursor.pointer,
    on: <BoxOn>[
      BoxOn(_narrow, BoxStyle(margin: Insets.zero)),
      BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(44))),
      BoxOn(BoxWhen.disabled, BoxStyle(cursor: BoxCursor.normal)),
    ],
  );
  static const BoxStyle _more = BoxStyle(padding: Insets.all(Length.px(8)));

  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final List<CompareField> shown = _all ? widget.fields : widget.fields.take(_most).toList();
    final BoxStyle muted = BoxStyle(color: c.muted);
    return StyledBox(styles: const <BoxStyle>[
      _table
    ], children: <Widget>[
      StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[
        _row,
        _head,
        muted
      ], children: <Widget>[
        for (final String each in <String>['Field', 'Yours', widget.server]) StyledBox.text(each, tag: BoxTag.span),
      ]),
      StyledBox(
        semantics: BoxSemantics(role: BoxRole.list, label: widget.label),
        children: <Widget>[
          for (final (int at, CompareField each) in shown.indexed)
            StyledBox(
              key: ValueKey<String>(each.path),
              semantics: BoxSemantics(role: BoxRole.listItem, label: '${each.label}. Yours: ${each.yours}. ${widget.server}: ${each.server}'),
              styles: <BoxStyle>[_row, if (at > 0) BoxStyle(border: BoxLines.only(top: BoxLine(1, c.border)))],
              children: <Widget>[
                StyledBox.text(each.label, tag: widget.code ? BoxTag.code : BoxTag.span, styles: <BoxStyle>[_label, if (widget.code) monoOf(c)]),
                if (each.clashes)
                  StyledBox(
                    semantics: BoxSemantics(role: BoxRole.radioGroup, label: 'Keep for ${each.label}'),
                    styles: const <BoxStyle>[_sides],
                    children: <Widget>[
                      _choice(c, each, MergeSide.mine, 'Yours', each.yours),
                      _choice(c, each, MergeSide.server, widget.server, each.server),
                    ],
                  )
                else ...<Widget>[
                  _cell(c, 'Yours', each.yours, taken: each.taken == null ? null : each.taken == MergeSide.mine),
                  _cell(c, widget.server, each.server, taken: each.taken == null ? null : each.taken == MergeSide.server),
                ],
              ],
            ),
        ],
      ),
      if (shown.length < widget.fields.length)
        StyledBox(styles: const <BoxStyle>[_more], children: <Widget>[Button.outline(label: 'Show all ${countOf(widget.fields.length, 'field')}', size: ButtonSize.sm, onPressed: () => setState(() => _all = true))]),
    ]);
  }

  static String _idOf(CompareField field, MergeSide side) => 'side:${field.path}-${side.name}';

  Widget _choice(WorkColors c, CompareField field, MergeSide side, String name, String value) {
    final bool chosen = field.taken == side;
    // Of two that nobody has chosen from yet the first takes the Tab key.
    final bool stop = chosen || (field.taken == null && side == MergeSide.mine);
    return StyledBox(
      id: _idOf(field, side),
      tag: BoxTag.button,
      disabled: widget.disabled,
      tabIndex: stop ? 0 : -1,
      onTap: () => widget.onChoose?.call(field, side),
      onKey: (KeyPress press) => _onKey(press, field, side),
      semantics: BoxSemantics(role: BoxRole.radio, checked: chosen, label: '$name: $value'),
      styles: <BoxStyle>[
        _press,
        BoxStyle(
          background: chosen ? c.selected : c.editor,
          border: BoxLines.all(BoxLine(1, chosen ? c.ring : c.border)),
          on: <BoxOn>[if (!chosen) BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover))],
        ),
      ],
      children: <Widget>[_cell(c, name, value, taken: field.taken == null ? null : chosen)],
    );
  }

  bool _onKey(KeyPress press, CompareField field, MergeSide side) {
    if (press.control || press.alt || press.meta || !const <BoxKey>{BoxKey.arrowLeft, BoxKey.arrowRight, BoxKey.arrowUp, BoxKey.arrowDown}.contains(press.key)) return false;
    final MergeSide other = side == MergeSide.mine ? MergeSide.server : MergeSide.mine;
    widget.onChoose?.call(field, other);
    PageWindow.of(context).focus(_idOf(field, other));
    return true;
  }

  /// The value that stays has a check, the other one is quieter.
  Widget _cell(WorkColors c, String side, String value, {required bool? taken}) => StyledBox(styles: const <BoxStyle>[
        BoxStyle(minWidth: Length.zero)
      ], children: <Widget>[
        StyledBox.text(side, tag: BoxTag.span, semantics: BoxSemantics.decoration, styles: <BoxStyle>[_side, BoxStyle(color: c.muted)]),
        StyledBox(styles: const <BoxStyle>[
          _line
        ], children: <Widget>[
          if (taken ?? false) StyledBox(tag: BoxTag.span, semantics: BoxSemantics.decoration, styles: <BoxStyle>[_check, BoxStyle(color: c.inkOf(WorkTone.success))], children: <Widget>[ArcaneIcon.check(size: IconSize.sm)]),
          StyledBox.text(value, tag: widget.code ? BoxTag.code : BoxTag.span, styles: <BoxStyle>[_value, if (widget.code) monoOf(c), if (taken == false) BoxStyle(color: c.muted)]),
        ]),
      ]);
}
