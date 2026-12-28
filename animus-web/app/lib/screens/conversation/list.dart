import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/pick/file_picker.dart' show isConversation;
import '../../state/library.dart';

/// The list of behaviors that read as a conversation.
const ListSpec conversationList = ListSpec(kind: DocumentKind.behavior, conversations: true, label: 'Conversations', note: _note, takes: isConversation);

/// Who says it.
String _note(Editor editor, LibraryEntry entry) {
  final List<AnimusDocument> documents = editor.store.workspace?.documents ?? const <AnimusDocument>[];
  return namesLine(<String>[
    for (final String npc in (_speakers[documents] ??= _read(documents))[entry.id] ?? const <String>[]) editor.actions.nameOf(DocumentKind.npc, npc),
  ]);
}

/// The NPCs that run each behavior, kept while the files are the same.
final Expando<Map<String, List<String>>> _speakers = Expando<Map<String, List<String>>>('speakers');

Map<String, List<String>> _read(List<AnimusDocument> documents) {
  final Map<String, List<String>> speakers = <String, List<String>>{};
  for (final AnimusDocument document in documents) {
    if (document.kind != DocumentKind.npc) continue;
    for (final Object? behavior in asList(asMap(document.json)['behaviors'])) {
      if (behavior is String) (speakers[behavior] ??= <String>[]).add(document.id);
    }
  }
  return speakers;
}
