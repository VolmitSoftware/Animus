import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../model/document_kind.dart';

/// The bar over a page that is no file: its name, and on a phone the way back
/// to the list.
class PageBar extends StatelessWidget {
  const PageBar(this.title, {this.back, this.backLabel = 'All files', this.end = const <Widget>[], this.phoneBack = true, super.key});

  final String title;

  /// Leads somewhere else than to the list, also on a wide page.
  final VoidCallback? back;
  final String backLabel;
  final List<Widget> end;

  /// Off for a page outside of a workspace, which has no list.
  final bool phoneBack;

  static const BoxStyle _title = BoxStyle(fontSize: Length.px(13), weight: 600, margin: Insets.all(Length.zero), minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, padding: Insets.symmetric(horizontal: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    final VoidCallback? back = this.back ?? (editor.phone && phoneBack ? () => editor.actions.showList(DocumentKind.npc) : null);
    return WorkBar.header(
      label: title,
      start: <Widget>[if (back != null) IconButton(icon: ArcaneIcon.chevronLeft(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: backLabel, onPressed: back)],
      middle: StyledBox.text(title, tag: BoxTag.h1, title: title, styles: const <BoxStyle>[_title]),
      end: end,
    );
  }
}
