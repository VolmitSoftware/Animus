import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// The name of an item in a list with its place in front: "2  world 12, 64, -8".
class NumberedWords extends StatelessWidget {
  const NumberedWords(this.number, this.words, {super.key});

  final int number;
  final String words;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, columnGap: Length.px(10), minWidth: Length.zero, tabularFigures: true);
  static const BoxStyle _number = BoxStyle(minWidth: Length.px(18), shrink: 0, textAlign: TextAlign.right);
  static const BoxStyle _words = BoxStyle(minWidth: Length.zero, overflowX: BoxOverflow.hidden, whiteSpace: WhiteSpace.nowrap, ellipsis: true);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        StyledBox.text('$number', styles: <BoxStyle>[_number, BoxStyle(color: WorkColors.of(context).muted)]),
        StyledBox.text(words, styles: const <BoxStyle>[_words]),
      ]);
}
