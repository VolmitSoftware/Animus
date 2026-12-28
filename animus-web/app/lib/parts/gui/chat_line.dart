import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/gui/gui_text.dart';
import '../game_text.dart';

/// One line of a chat, or a note beside it.
class ChatLine extends StatelessWidget {
  const ChatLine({this.name, this.words = '', this.own = false, this.quiet = false, this.wrong = false, this.rule = false, this.icon, this.onTap, super.key});

  final String? name;
  final String words;

  /// The player says it.
  final bool own;

  /// A note, and no line of the chat.
  final bool quiet;
  final bool wrong;

  /// Stands between two runs.
  final bool rule;

  /// Before the words, such as an item.
  final Widget? icon;
  final VoidCallback? onTap;

  static const BoxStyle _row = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.start,
    columnGap: Length.px(8),
    width: Length.full,
    minWidth: Length.zero,
    padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(4)),
    textAlign: TextAlign.start,
  );
  static const BoxStyle _press = BoxStyle(
    cursor: BoxCursor.pointer,
    on: <BoxOn>[
      BoxOn(
        BoxWhen.coarsePointer,
        BoxStyle(
          padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(12)),
        ),
      ),
    ],
  );
  static const BoxStyle _name = BoxStyle(
    width: Length.px(64),
    shrink: 0,
    fontSize: Length.px(12),
    leading: 1.5,
    weight: 600,
    whiteSpace: WhiteSpace.nowrap,
    overflowX: BoxOverflow.hidden,
    ellipsis: true,
  );

  /// Text with colors of its own stands on a plate.
  static const BoxStyle _plate = BoxStyle(padding: Insets.only(top: Length.px(2)));
  static const BoxStyle _words = BoxStyle(
    grow: 1,
    basis: Length.zero,
    minWidth: Length.zero,
    wordBreaking: WordBreaking.breakWord,
    whiteSpace: WhiteSpace.preWrap,
  );
  static const BoxStyle _note = BoxStyle(fontSize: Length.px(12));
  static const BoxStyle _beside = BoxStyle(padding: Insets.only(left: Length.px(72)));
  static const BoxStyle _rule = BoxStyle(
    margin: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(6)),
  );

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    if (rule) {
      return StyledBox(
        semantics: BoxSemantics.decoration,
        styles: <BoxStyle>[
          _rule,
          BoxStyle(border: BoxLines.only(top: BoxLine(1, c.divider))),
        ],
      );
    }
    final VoidCallback? press = onTap;
    return StyledBox(
      tag: press == null ? BoxTag.div : BoxTag.button,
      onTap: press,
      title: press == null ? null : 'Show the step',
      semantics: BoxSemantics(live: wrong ? BoxLive.assertive : null),
      styles: <BoxStyle>[
        _row,
        if (press != null) _press,
        if (press != null)
          BoxStyle(
            on: <BoxOn>[
              BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover)),
              BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -2)),
            ],
          ),
      ],
      children: <Widget>[
        if (name case final String name)
          StyledBox.text(
            name,
            tag: BoxTag.span,
            title: name,
            styles: <BoxStyle>[
              _name,
              if (!quiet && guiFormatted(words)) _plate,
              BoxStyle(color: own ? c.link : c.muted),
            ],
          ),
        ?icon,
        if (!quiet && guiFormatted(words))
          StyledBox(tag: BoxTag.span, styles: const <BoxStyle>[_words], children: <Widget>[GameText(words, sample: false)])
        else
          StyledBox.text(
            words,
            tag: BoxTag.span,
            styles: <BoxStyle>[
              _words,
              if (quiet) _note,
              if (quiet && name == null && icon == null) _beside,
              BoxStyle(color: wrong ? c.inkOf(WorkTone.problem) : (quiet ? c.muted : c.ink)),
            ],
          ),
      ],
    );
  }
}
