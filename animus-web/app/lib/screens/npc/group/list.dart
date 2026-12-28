import '../../../frame/editor_scope.dart';
import '../../../frame/library/list_spec.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/plural.dart';
import '../../../model/animus_document.dart';
import '../../../model/document_kind.dart';
import '../../../state/library.dart';

/// The list of trait groups.
const ListSpec groupList = ListSpec(kind: DocumentKind.group, label: 'Trait groups', note: _note);

String _note(Editor editor, LibraryEntry entry) {
  final List<AnimusDocument> documents = editor.store.workspace?.documents ?? const <AnimusDocument>[];
  return countOf((_members[documents] ??= _count(documents))[entry.id] ?? 0, 'member');
}

/// How many NPCs name each group, kept while the files are the same.
final Expando<Map<String, int>> _members = Expando<Map<String, int>>('members');

Map<String, int> _count(List<AnimusDocument> documents) {
  final Map<String, int> members = <String, int>{};
  for (final AnimusDocument document in documents) {
    if (document.kind != DocumentKind.npc) continue;
    for (final String group in <String>{for (final Object? each in asList(asMap(document.json)['groups'])) if (each is String) each}) {
      members[group] = (members[group] ?? 0) + 1;
    }
  }
  return members;
}
