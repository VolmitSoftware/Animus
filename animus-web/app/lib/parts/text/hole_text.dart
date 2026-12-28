import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../mono.dart';

/// A text of the game with its `{{ holes }}` drawn as code.
class HoleText extends StatelessWidget {
  const HoleText(this.text, {super.key});

  final String text;

  static final RegExp _hole = RegExp(r'\{\{.*?\}\}|\{[a-z][a-z0-9_:.]*\}');
  static const BoxStyle _line = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero);
  static const BoxStyle _code = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(3)), corners: BoxCorners.all(Length.px(3)));

  @override
  Widget build(BuildContext context) {
    final List<RegExpMatch> holes = _hole.allMatches(text).toList();
    if (holes.isEmpty) return StyledBox.text(text, tag: BoxTag.span, title: text, styles: const <BoxStyle>[_line]);
    final WorkColors c = WorkColors.of(context);
    int at = 0;
    final List<Widget> parts = <Widget>[];
    for (final RegExpMatch hole in holes) {
      if (hole.start > at) parts.add(TextRun(text.substring(at, hole.start)));
      parts.add(StyledBox.text(hole[0]!, tag: BoxTag.span, styles: <BoxStyle>[_code, monoOf(c), BoxStyle(background: c.inset)]));
      at = hole.end;
    }
    if (at < text.length) parts.add(TextRun(text.substring(at)));
    return StyledBox(tag: BoxTag.span, title: text, styles: const <BoxStyle>[_line], children: parts);
  }
}
