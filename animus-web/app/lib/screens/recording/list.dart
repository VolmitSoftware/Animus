import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/page/movement_rows.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';

/// The list of recordings.
const ListSpec recordingList = ListSpec(
  kind: DocumentKind.recording,
  label: 'Recordings',
  note: _note,
  tip: _tip,
  sorts: <ListSort>[ListSort('length', 'Longest first', _longest)],
);

String _note(Editor editor, LibraryEntry entry) => switch (entry.summary.seconds) {
      final double seconds => '${seconds.toStringAsFixed(1)} s',
      null => '',
    };

String _tip(Editor editor, LibraryEntry entry) =>
    recordingRows(workspaceId: '', recordings: <LibraryEntry>[entry], npcs: editor.store.library(DocumentKind.npc), document: editor.store.document).single.meta ?? _note(editor, entry);

int _longest(LibraryEntry a, LibraryEntry b) => (b.summary.seconds ?? 0).compareTo(a.summary.seconds ?? 0);
