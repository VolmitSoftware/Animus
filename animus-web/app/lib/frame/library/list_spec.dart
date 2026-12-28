import 'package:arcane_ui/arcane_ui.dart';

import '../../model/document_kind.dart';
import '../../state/library.dart';
import '../../state/workspace_route.dart';
import '../editor_scope.dart';

/// How the list of one kind in the Library reads: its name, the short fact
/// on each row, and what it can be narrowed to and sorted by. The frame draws
/// it, with search, "Has problems", "Not applied" and the folders that every
/// list has. All of them stand in `library_specs.dart`.
final class ListSpec {
  const ListSpec({
    required this.kind,
    required this.label,
    required this.note,
    this.conversations = false,
    this.takes,
    this.tip,
    this.filters = const <ListFilter>[],
    this.sorts = const <ListSort>[],
    this.more = const <ExtraRows>[],
  });

  final DocumentKind kind;

  /// The conversations among the behaviors, or behaviors without them.
  final bool conversations;

  /// "Shops".
  final String label;

  /// The fact at the end of a row, such as "12 offers". Empty for none. The
  /// file may not be here yet: `LibraryEntry.summary` always is.
  final String Function(Editor editor, LibraryEntry entry) note;

  /// Leaves entries out of the list. Null takes all of [kind].
  final bool Function(Editor editor, LibraryEntry entry)? takes;

  /// The whole line about an entry, as the tooltip of its fact.
  final String Function(Editor editor, LibraryEntry entry)? tip;
  final List<ListFilter> filters;

  /// The orders besides that by name.
  final List<ListSort> sorts;

  /// Rows under the list that are no files of [kind].
  final List<ExtraRows> more;

  /// Its state in `EditorView.listState`.
  String get id => conversations ? 'conversation' : kind.wireName;
}

/// A tick under "Show".
final class ListFilter {
  const ListFilter(this.id, this.label, this.takes);

  final String id, label;
  final bool Function(Editor editor, LibraryEntry entry) takes;
}

/// An order under "Sort".
final class ListSort {
  const ListSort(this.id, this.label, this.compare);

  final String id, label;
  final int Function(LibraryEntry a, LibraryEntry b) compare;
}

/// More rows under a heading of their own, such as the NPCs that hold points
/// of their own under the routes.
final class ExtraRows {
  const ExtraRows(this.label, this.rows, {this.filter});

  final String label;

  /// The [ListFilter] that shows these rows. Without one every filter hides
  /// them.
  final String? filter;
  final List<ExtraRow> Function(Editor editor, String workspaceId) rows;
}

final class ExtraRow {
  const ExtraRow({required this.key, required this.name, required this.route, this.leading, this.note});

  final String key, name;
  final EditorRoute route;
  final Widget? leading;
  final String? note;
}
