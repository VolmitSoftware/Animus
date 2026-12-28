import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// A [WorkGroup] whose content fades in only when somebody opens it. The kit
/// fades it on every new page as well, where the rows come after their headings.
class FoldGroup extends StatefulWidget {
  const FoldGroup({required this.label, required this.open, required this.onToggle, required this.builder, this.depth = 0, this.id, this.summary, this.count, this.tip, this.tipHref, this.marks = const <Widget>[], this.tools = const <Widget>[], super.key});

  final String label;
  final bool open;
  final ValueChanged<bool> onToggle;

  /// Built only while the group is open.
  final Widget Function() builder;

  /// How far the group is inside another one.
  final int depth;
  final String? id;
  final String? summary;
  final int? count;
  final String? tip, tipHref;
  final List<Widget> marks, tools;

  /// Shows where a group in a group ends, as its rows look like the next ones.
  static const BoxStyle inner = BoxStyle(padding: Insets.only(left: Length.px(14), bottom: Length.px(6)));

  @override
  State<FoldGroup> createState() => _FoldGroupState();
}

class _FoldGroupState extends State<FoldGroup> {
  bool _fades = false;

  @override
  void didUpdateWidget(FoldGroup oldWidget) {
    if (widget.open && !oldWidget.open) _fades = true;
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, shrink: 0);
  static String _set(int count) => 'Set $count';
  static Widget _nothing() => const StyledBox();

  @override
  Widget build(BuildContext context) => StyledBox(tag: BoxTag.section, styles: <BoxStyle>[_column, if (widget.depth > 0) FoldGroup.inner], children: <Widget>[
        WorkGroup(
          id: widget.id,
          label: widget.label,
          open: widget.open,
          onToggle: widget.onToggle,
          summary: widget.summary,
          count: widget.count,
          countLabel: _set,
          tip: widget.tip,
          tipHref: widget.tipHref,
          marks: widget.marks,
          tools: widget.tools,
          builder: _nothing,
        ),
        if (widget.open) _fades ? WorkFade(show: 'open', child: widget.builder()) : widget.builder(),
      ]);
}
