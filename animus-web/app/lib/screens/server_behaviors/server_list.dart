import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart' show setServerBehavior;
import '../../logic/inspect/server_behaviors.dart';
import '../../logic/offline/new_documents.dart' show newServerBehaviors;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';

const String _listId = DocumentKind.serverBehaviorsId;

/// The list [latest] with [ids] in the place of those it has.
JsonMap withListed(Object? latest, List<Object?> ids) => <String, Object?>{...asMap(latest), 'schemaVersion': 1, 'behaviors': ids};

/// Turns the behavior [id] into one that runs on the server, or back into one
/// for NPCs. The list of those that run names it from then on, as one step.
void setOnServer(Editor editor, String id, bool on) {
  final AnimusDocument? list = editor.store.shown(DocumentKind.serverBehaviors, _listId);
  final List<Object?> listed = asList(asMap(list?.json)['behaviors']);
  final bool there = listed.contains(id), full = on && !there && listed.length >= serverBehaviorsMaximum;
  editor.store.commit(
    label: on ? 'run on the server' : 'run on NPCs',
    documents: <DocumentChange>[
      DocumentChange.update(DocumentKind.behavior, id, (Object? latest) => setServerBehavior(asMap(latest), on)),
      if (list == null && on)
        DocumentChange(DocumentKind.serverBehaviors, _listId, prettyJson(newServerBehaviors(<String>[id])))
      else if (list != null && on != there && !full)
        DocumentChange.update(DocumentKind.serverBehaviors, _listId, (Object? latest) {
          final List<Object?> now = asList(asMap(latest)['behaviors']);
          return withListed(latest, on ? <Object?>[...now, if (!now.contains(id)) id] : <Object?>[for (final Object? each in now) if (each != id) each]);
        }),
    ],
  );
  editor.toasts.undoable(switch ((on, there)) {
    (true, _) when full => 'Runs on the server once the list has room. It is full',
    (true, false) => 'Added to Server behaviors',
    (true, true) => 'Runs on the server',
    (false, true) => 'Removed from Server behaviors',
    (false, false) => 'Runs on NPCs',
  });
}
