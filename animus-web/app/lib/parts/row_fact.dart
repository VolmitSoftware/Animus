import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// The short fact of a row, before its marks.
class RowFact extends StatelessWidget {
  const RowFact(this.text, {this.tip, this.shares = false, super.key});

  final String text;

  /// The whole line, for a fact that is the short form of one.
  final String? tip;

  /// Whether marks follow it in a narrow list. The fact gives them the room
  /// then, so that the name keeps its own.
  final bool shares;

  static const BoxStyle _fact = BoxStyle(fontSize: Length.px(12), whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero, maxWidth: Length.percent(45), shrink: 1);
  static const BoxStyle _less = BoxStyle(maxWidth: Length.percent(35));

  @override
  Widget build(BuildContext context) => StyledBox.text(text, tag: BoxTag.span, title: tip ?? text, styles: <BoxStyle>[_fact, if (shares) _less, BoxStyle(color: WorkColors.of(context).muted)]);
}
