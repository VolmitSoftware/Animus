import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../parts/mono.dart';

/// A value that is only read, in the place of a control.
class Fact extends StatelessWidget {
  const Fact(this.text, {this.tone = WorkTone.neutral, super.key}) : code = false;

  /// An address, a key or an id.
  const Fact.code(this.text, {super.key})
      : tone = WorkTone.neutral,
        code = true;

  final String text;
  final WorkTone tone;
  final bool code;

  static const BoxStyle _words = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.anywhere, leading: 1.35, padding: Insets.symmetric(vertical: Length.px(3)));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox.text(text, tag: code ? BoxTag.code : BoxTag.span, styles: <BoxStyle>[_words, if (code) monoOf(c), if (tone != WorkTone.neutral) BoxStyle(color: c.inkOf(tone))]);
  }
}

/// How a server stands: a dot and the word for it.
class StateWord extends StatelessWidget {
  const StateWord(this.words, this.tone, {super.key});

  final String words;
  final WorkTone tone;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, columnGap: Length.px(6), fontSize: Length.px(12), whiteSpace: WhiteSpace.nowrap, shrink: 0);
  static const BoxStyle _dot = BoxStyle(display: BoxDisplay.block, width: Length.px(7), height: Length.px(7), corners: BoxCorners.round, shrink: 0);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(tag: BoxTag.span, styles: <BoxStyle>[
      _line,
      BoxStyle(color: c.muted)
    ], children: <Widget>[
      if (tone != WorkTone.neutral) StyledBox(tag: BoxTag.span, semantics: BoxSemantics.decoration, styles: <BoxStyle>[_dot, BoxStyle(background: c.inkOf(tone))]),
      StyledBox.text(words, tag: BoxTag.span),
    ]);
  }
}

/// A value with what can be done about it at the end of the line.
class FactLine extends StatelessWidget {
  const FactLine(this.fact, {this.act, super.key});

  final Widget fact;
  final Widget? act;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, wrap: true, columnGap: Length.px(8), rowGap: Length.px(4), grow: 1, minWidth: Length.zero);
  static const BoxStyle _fact = BoxStyle(grow: 1, basis: Length.px(140), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        StyledBox(styles: const <BoxStyle>[_fact], children: <Widget>[fact]),
        ?act,
      ]);
}

/// The picture of a row in the width of a face, so that the names of files
/// with a face and with an icon start at one line.
class RowPicture extends StatelessWidget {
  const RowPicture(this.picture, {super.key});

  final Widget picture;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, width: Length.px(20), shrink: 0);

  @override
  Widget build(BuildContext context) => StyledBox(tag: BoxTag.span, styles: const <BoxStyle>[_box], children: <Widget>[picture]);
}
