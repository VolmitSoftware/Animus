part of 'editor_store.dart';

/// A workspace that was left while the browser refused its last edit: what
/// was typed, over the copy that is stored.
class _LeftUnsaved {
  _LeftUnsaved(this.workspace, this.stored, this.steps, this.problem, this.reason);

  WorkspaceSnapshot workspace;
  WorkspaceSnapshot? stored;
  final StoredSteps steps;
  final String? problem, reason;

  /// Moves along when the stored copy gets another name.
  void follow(WorkspaceSnapshot from, WorkspaceSnapshot to) {
    if (stored?.generation != from.generation) return;
    workspace = workspace.next(name: to.name);
    stored = to;
  }
}

/// Which workspace is open: opening, making, leaving and deleting them. An
/// edit still on its way is stored before its workspace gives way, and one
/// that the browser refused waits here until its workspace opens again.
extension StoreOpening on EditorStore {
  /// The workspace left last with an edit that is stored nowhere.
  WorkspaceSnapshot? get leftUnsaved => _left.values.lastOrNull?.workspace;

  /// Waits for the edits that were made up to now, and for those made
  /// meanwhile.
  Future<void> _allStored() async {
    while (_pending > 0) {
      await _queue;
    }
  }

  /// The open workspace with every edit made so far in it: what a change
  /// that writes whole files starts from.
  Future<WorkspaceSnapshot?> settledWorkspace() async {
    await _allStored();
    return _workspace;
  }

  /// Puts the last deleted workspace back, with a fresh generation.
  Future<WorkspaceSnapshot?> restoreDeleted() async {
    final WorkspaceSnapshot? deleted = _deleted;
    if (deleted == null) return null;
    final WorkspaceSnapshot restored = deleted.atGeneration(1);
    await repository.save(restored);
    events.announce(WorkspaceEvent(WorkspaceEventKind.saved, restored.id, generation: 1));
    _deleted = null;
    await refreshWorkspaces();
    return restored;
  }

  /// Imports a picked folder or zip as a new workspace and opens it. With
  /// [requireDocuments], a pick without documents throws [NoDocumentsFound]
  /// and saves nothing; [zip] says how it was picked, for that message.
  Future<WorkspaceSnapshot> openFiles(String name, Map<String, Uint8List> files, {bool requireDocuments = false, bool zip = false}) async {
    final int asked = ++_asks;
    final DataFolderResult result = openDataFolder(files, schemas);
    if (requireDocuments && result.documents.isEmpty) throw NoDocumentsFound(emptyPickProblem(name, files, zip: zip));
    final WorkspaceSnapshot snapshot = WorkspaceSnapshot(
      id: _newId(),
      name: name,
      generation: 1,
      documents: result.documents,
      resources: result.resources,
    );
    await repository.save(snapshot);
    events.announce(WorkspaceEvent(WorkspaceEventKind.saved, snapshot.id, generation: 1));
    onWorkspaceCreated?.call();
    await _allStored();
    if (asked == _asks) {
      _opened(snapshot, upgraded: result.upgraded);
      _ignored = result.ignored;
      await _claim(snapshot.id);
    }
    _workspaces = await repository.list();
    _listed = true;
    _changed();
    return snapshot;
  }

  /// Opens the workspace for a paired server, creating it empty the first
  /// time, with its saved undo and redo steps. Its documents are the ones
  /// read from the server so far; the library lists the whole catalog. A
  /// workspace named before the server said its name takes [name].
  Future<WorkspaceSnapshot> openServerWorkspace(String id, String name, ServerBinding binding) async {
    final int asked = ++_asks;
    await _allStored();
    WorkspaceSnapshot? snapshot = _workspace?.id == id ? _workspace : await repository.load(id);
    if (snapshot == null) {
      snapshot = WorkspaceSnapshot(id: id, name: name, generation: 1, documents: const <AnimusDocument>[], server: binding);
      await repository.save(snapshot);
      events.announce(WorkspaceEvent(WorkspaceEventKind.saved, id, generation: 1));
    }
    if (_workspace?.id != id) {
      final StoredSteps steps = await _storedSteps(id);
      await _allStored();
      if (asked != _asks) return snapshot;
      _opened(snapshot, steps: steps);
      await _claim(id);
    }
    if (name.trim().isNotEmpty) {
      await _enqueue(() async {
        final WorkspaceSnapshot? open = _workspace;
        if (open != null && open.id == id && open.name != name) await _save(open, open.next(name: name));
      });
    }
    _workspaces = await repository.list();
    _listed = true;
    _changed();
    return _workspace?.id == id ? _workspace! : snapshot;
  }

  /// Opens a stored workspace with its saved undo and redo steps; returns
  /// false when it does not exist, or when something else was asked for
  /// before it was read.
  Future<bool> openWorkspace(String id) async {
    final int asked = ++_asks;
    if (_workspace?.id == id) return true;
    await _allStored();
    final WorkspaceSnapshot? snapshot = await repository.load(id);
    final StoredSteps steps = snapshot == null ? noSteps : await _storedSteps(id);
    await _allStored();
    if (asked != _asks) return _workspace?.id == id;
    _opened(snapshot, steps: steps);
    if (snapshot == null) {
      _left.remove(id);
      _problem = 'There is no workspace "$id" in this browser.';
      _release();
    } else {
      await _claim(id);
      await _enqueue(() => _upgrade(id));
    }
    _changed();
    return snapshot != null;
  }

  /// Makes [snapshot], as stored, the open workspace, with the edit that was
  /// left unsaved in it when nobody has changed it since.
  void _opened(WorkspaceSnapshot? snapshot, {StoredSteps steps = noSteps, List<String> upgraded = const <String>[]}) {
    if (_workspace case final WorkspaceSnapshot open when _unsaved) {
      _left[open.id] = _LeftUnsaved(open, _stored, (undo: List<HistoryStep>.of(_undo), redo: List<HistoryStep>.of(_redo)), _problem, _unsavedReason);
    }
    final _LeftUnsaved? left = snapshot == null ? null : _left.remove(snapshot.id);
    final bool kept = left != null && left.stored?.generation == snapshot!.generation;
    _workspaceSession++;
    _waiting = null;
    _workspace = kept ? left.workspace : snapshot;
    _stored = snapshot;
    _takeSteps(kept ? left.steps : steps);
    _ignored = const <String>[];
    _upgraded = upgraded;
    _unsaved = kept;
    _unsavedReason = left?.reason;
    _problem = kept ? left.problem : (left == null ? null : reloadedFromOtherTab);
  }

  /// Upgrades a local workspace's NPCs and groups below the current schema
  /// and stores the result, outside the undo history.
  Future<void> _upgrade(String id) async {
    final WorkspaceSnapshot? open = _workspace;
    if (open == null || open.id != id || open.server != null) return;
    final (List<AnimusDocument> documents, List<String> upgraded) = _upgradedDocuments(open.documents);
    if (upgraded.isEmpty) return;
    _upgraded = upgraded;
    await _save(open, open.next(documents: documents));
  }

  /// [documents] with each NPC and group below the current schema upgraded
  /// ([upgradeSource]) and validated again, and the paths that were.
  (List<AnimusDocument>, List<String>) _upgradedDocuments(List<AnimusDocument> documents) {
    final List<String> upgraded = <String>[];
    final List<AnimusDocument> next = <AnimusDocument>[];
    for (final AnimusDocument document in documents) {
      final SchemaUpgrade? upgrade = upgradeSource(document.kind, document.source);
      if (upgrade != null) upgraded.add(document.path);
      next.add(upgrade == null ? document : validateSource(DocumentLocation(document.kind, document.id), document.path, upgrade.source, schemas));
    }
    return (next, upgraded);
  }

  /// Closes the open workspace as soon as its last edit is stored.
  Future<void> closeWorkspace() async {
    final int asked = ++_asks;
    if (_pending > 0) await _allStored();
    if (asked == _asks) _close();
  }

  void _close() {
    _opened(null);
    _release();
    _changed();
  }

  /// Deletes a workspace and its history. [restoreDeleted] brings the last
  /// one back while this page is open.
  Future<void> deleteWorkspace(String id) async {
    if (_workspace?.id == id) await _allStored();
    _deleted = await loadWorkspace(id);
    await repository.delete(id);
    await repository.clearHistory(id, HistoryStack.undo);
    await repository.clearHistory(id, HistoryStack.redo);
    events.announce(WorkspaceEvent(WorkspaceEventKind.deleted, id));
    if (_workspace?.id == id) _close();
    _left.remove(id);
    _allCode.remove(id);
    await refreshWorkspaces();
  }
}
