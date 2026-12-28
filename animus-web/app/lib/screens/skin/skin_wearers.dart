import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/library/file_list.dart' show plainRows;
import '../../logic/npc/skin_edits.dart';
import '../../logic/page/file_facts.dart' show npcLine;
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/workspace_route.dart';

/// The NPCs and trait groups that wear a skin.
class SkinWearers extends StatelessWidget {
  const SkinWearers(this.id, {super.key});

  final String id;

  static const BoxStyle _part = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero, padding: Insets.only(left: Length.px(4), top: Length.px(8), right: Length.px(4)));
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));
  static const BoxStyle _long = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(480));

  @override
  Widget build(BuildContext context) => Watch<(Object?, int, int)>(
        read: (Editor editor) => (editor.store.workspace?.documents, editor.store.libraryRevisionOf(DocumentKind.npc), editor.store.libraryRevisionOf(DocumentKind.group)),
        also: id,
        builder: (BuildContext context, Editor editor, (Object?, int, int) now) => _list(editor),
      );

  Widget _list(Editor editor) {
    final Set<String> groups = <String>{
      for (final AnimusDocument each in skinWearers(editor.store.workspace?.documents ?? const <AnimusDocument>[], id))
        if (each.kind == DocumentKind.group) each.id,
    };
    final List<LibraryEntry> wearers = <LibraryEntry>[
      // The list of the server knows the skin of NPCs that are not read yet.
      for (final LibraryEntry each in editor.store.library(DocumentKind.npc)) if (each.summary.skin == id) each,
      for (final LibraryEntry each in editor.store.library(DocumentKind.group)) if (groups.contains(each.id)) each,
    ];
    return StyledBox(tag: BoxTag.section, styles: const <BoxStyle>[
      _part
    ], children: <Widget>[
      WorkHeading('Worn by', actions: <Widget>[if (wearers.isNotEmpty) WorkCount(wearers.length, label: countOf(wearers.length, 'wearer'))]),
      if (wearers.isEmpty)
        const StyledBox(styles: <BoxStyle>[_words], children: <Widget>[MutedLine('Nobody')])
      else if (wearers.length > plainRows)
        StyledBox(styles: const <BoxStyle>[
          _long
        ], children: <Widget>[
          WorkLongList(label: 'Worn by', ids: <String>[for (final LibraryEntry each in wearers) _rowId(each)], row: (int at) => _row(editor, wearers[at])),
        ])
      else
        WorkList(label: 'Worn by', children: <Widget>[for (final LibraryEntry each in wearers) _row(editor, each)]),
    ]);
  }

  static String _rowId(LibraryEntry entry) => 'wearer:${entry.key}';

  WorkRow _row(Editor editor, LibraryEntry entry) => WorkRow(
        id: _rowId(entry),
        name: entry.kind == DocumentKind.group ? 'Group ${entry.name}' : entry.name,
        leading: FileFace(entry, size: 20),
        marks: <Widget>[if (npcLine(entry.summary) case final String line when entry.kind == DocumentKind.npc) RowFact(line)],
        href: DocumentRoute(editor.store.workspace!.id, entry.kind, entry.id).format(),
      );
}
