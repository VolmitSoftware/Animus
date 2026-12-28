import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_words.dart' show startLine;
import '../../model/document_kind.dart';
import '../../parts/pick/file_picker.dart' show isConversation;
import '../../state/library.dart';

/// The list of behaviors that are no conversation.
const ListSpec behaviorList = ListSpec(kind: DocumentKind.behavior, label: 'Behaviors', note: _note, takes: _takes);

bool _takes(Editor editor, LibraryEntry entry) => !isConversation(editor, entry);

String _note(Editor editor, LibraryEntry entry) {
  final Object? json = editor.store.document(entry.kind, entry.id)?.json;
  return startLine(events: entry.summary.triggers, triggers: json is JsonMap ? asList(json['triggers']) : null);
}
