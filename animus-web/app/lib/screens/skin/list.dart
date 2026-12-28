import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/npc/skin_edits.dart' show skinWearersOf;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';

/// The list of skins.
const ListSpec skinList = ListSpec(kind: DocumentKind.skin, label: 'Skins', note: _note);

String _note(Editor editor, LibraryEntry entry) {
  final int wearers = skinWearersOf(editor.store.workspace?.documents ?? const <AnimusDocument>[])[entry.id]?.length ?? 0;
  return wearers == 0 ? '' : 'Worn by $wearers';
}
