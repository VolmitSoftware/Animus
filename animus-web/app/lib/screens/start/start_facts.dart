import 'dart:async';

import '../../logic/change_sets.dart';
import '../../logic/page/recent.dart';
import '../../model/animus_document.dart';
import '../../model/display_name.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../services/server/server_profiles.dart' show KeyValueStore;
import '../../state/editor_store.dart';
import '../../state/workspace_repository.dart';

/// What Start tells of a stored workspace beyond its name: how many files are
/// not applied, and the character that was open last in it.
final class StartFacts {
  const StartFacts({this.pending = 0, this.npcs = const <String>{}, this.npcId, this.npcName, this.npc = DocumentSummary.empty});

  final int pending;

  /// The ids of its characters.
  final Set<String> npcs;
  final String? npcId, npcName;
  final DocumentSummary npc;

  static StartFacts of(WorkspaceSnapshot workspace, List<String> recent) {
    AnimusDocument? npc;
    for (final String key in recent) {
      if (!key.startsWith('${DocumentKind.npc.wireName}:')) continue;
      npc = workspace.byKey[key];
      if (npc != null) break;
    }
    final Iterable<AnimusDocument> npcs = workspace.documents.where((AnimusDocument each) => each.kind == DocumentKind.npc);
    npc ??= npcs.firstOrNull;
    final int pending = workspace.server == null ? 0 : pendingDrafts(workspace.documents, workspace.server!).length;
    if (npc == null) return StartFacts(pending: pending);
    final DocumentSummary summary = summarizeDocument(DocumentKind.npc, npc.id, npc.json);
    return StartFacts(pending: pending, npcs: <String>{for (final AnimusDocument each in npcs) each.id}, npcId: npc.id, npcName: displayName(DocumentKind.npc, npc.id, summary.name), npc: summary);
  }
}

/// Reads workspaces for Start one after the other, each once as long as
/// nobody saves it.
final class StartReader {
  StartReader(this._store, this._settings, this._changed);

  final EditorStore _store;
  final KeyValueStore _settings;
  final void Function() _changed;
  final Map<String, (int, StartFacts)> _read = <String, (int, StartFacts)>{};
  final Set<String> _asked = <String>{};
  Future<void> _queue = Future<void>.value();

  /// Counts what was read, for the parts that show it.
  int get revision => _revision;
  int _revision = 0;

  StartFacts? operator [](String workspaceId) => _read[workspaceId]?.$2;

  void ask(WorkspaceSummary workspace) {
    if (_read[workspace.id]?.$1 == workspace.generation || !_asked.add('${workspace.id} ${workspace.generation}')) return;
    _queue = _queue.then((void _) async {
      try {
        final WorkspaceSnapshot? stored = await _store.loadWorkspace(workspace.id);
        if (stored == null) return;
        _read[workspace.id] = (workspace.generation, StartFacts.of(stored, decodeRecent(_settings.read(recentStorageKey(workspace.id)))));
        _revision++;
        _changed();
      } on Object {
        // The row still opens the workspace, which says what is wrong with it.
      }
    });
  }
}
