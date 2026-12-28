import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// In place of a list whose search or filter leaves nothing.
class NoMatches extends StatelessWidget {
  const NoMatches(this.onClear, {super.key});

  /// Ends the search and the filters.
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => WorkEmpty(title: 'No matches', actions: <Widget>[Button.outline(label: 'Clear search', size: ButtonSize.sm, onPressed: onClear)]);
}
