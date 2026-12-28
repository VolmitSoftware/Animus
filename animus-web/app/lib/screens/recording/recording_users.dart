import '../../logic/gui/gui_json.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';

/// Every file that plays the recording [id]: an NPC that walks it, a route
/// with it as a step, or a behavior that starts it.
List<(DocumentKind, String)> recordingUsers(Iterable<AnimusDocument> documents, String id) => <(DocumentKind, String)>[
      for (final AnimusDocument each in documents)
        if (_kinds.contains(each.kind) && _played(each.json).contains(id)) (each.kind, each.id),
    ];

const Set<DocumentKind> _kinds = <DocumentKind>{DocumentKind.npc, DocumentKind.group, DocumentKind.route, DocumentKind.behavior};

final Expando<Set<String>> _known = Expando<Set<String>>('recordings of a file');

/// The recordings that a file names, kept for as long as it says the same.
Set<String> _played(Object? json) => json is JsonMap ? _known[json] ??= _find(json, <String>{}) : const <String>{};

Set<String> _find(Object? value, Set<String> found) {
  if (value is List<Object?>) {
    for (final Object? each in value) {
      _find(each, found);
    }
  } else if (value is JsonMap) {
    if (value['recording'] case final String id) found.add(id);
    for (final Object? each in value.values) {
      if (each is JsonMap || each is List<Object?>) _find(each, found);
    }
  }
  return found;
}
