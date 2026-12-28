import 'package:arcane_ui/arcane_ui.dart';

/// Keeps an icon at its size beside words that are cut in a narrow place. It
/// would get narrower with them.
class Firm extends StatelessWidget {
  const Firm(this.child, {super.key});

  final Widget child;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.inlineFlex, shrink: 0);

  @override
  Widget build(BuildContext context) => StyledBox(tag: BoxTag.span, styles: const <BoxStyle>[_box], children: <Widget>[child]);
}
