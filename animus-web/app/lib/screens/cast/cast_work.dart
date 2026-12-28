import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/change_sets.dart' show DraftState;
import '../../logic/npc/group_model.dart';
import '../../logic/npc/module_rows.dart' show moduleName;
import '../../logic/npc/npc_bulk.dart';
import '../../logic/npc/npc_catalog.dart';
import '../../logic/npc/npc_paths.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show parseDocumentKey;
import '../../state/document_loader.dart' show LoadResult;
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../../state/workspace_route.dart';

/// The path of a folder that somebody typed. A space can stand in no name, so
/// it becomes a dash.
String typedFolder(String text) => normalizeNpcFolder(text.trim().replaceAll(RegExp(r'\s+'), '-'));

/// What a folder of NPCs is called.
String castFolderName(String folder) => folder.isEmpty ? 'No folder' : folder;

/// Changes several NPCs in one step of Undo and says what became of them.
final class CastWork {
  const CastWork(this.editor);

  final Editor editor;

  EditorStore get _store => editor.store;

  /// The id of every NPC, also those that only the server has read so far.
  Set<String> get _taken => <String>{for (final LibraryEntry each in _store.library(DocumentKind.npc)) each.id};

  String _named(String id) => editor.actions.nameOf(DocumentKind.npc, id);

  /// The NPCs [ids] as files, read from the server first where they are not
  /// here. Says which could not be read and leaves them out.
  Future<List<NpcEntry>> read(Iterable<String> ids, {Iterable<DocumentRef> also = const <DocumentRef>[]}) async {
    final LiveSession? session = editor.session;
    if (session != null) {
      final LoadResult result = await session.ensureLoaded(<DocumentRef>[for (final String id in ids) DocumentRef(DocumentKind.npc, id), ...also]);
      if (!result.complete) {
        final List<String> names = <String>[for (final String key in result.failed) _named(parseDocumentKey(key)?.$2 ?? key)];
        editor.toasts.say('Could not read ${namesLine(names)} from the server. ${result.reason?.text ?? 'Try again.'}', tone: WorkTone.problem);
      }
    }
    await _store.settledWorkspace();
    return <NpcEntry>[
      for (final String id in ids)
        if (_store.document(DocumentKind.npc, id) case final AnimusDocument document) NpcEntry.of(document),
    ];
  }

  /// Writes [edit] of the NPCs [ids] as one step. [done] stands before the
  /// count, such as `Tag guard added to`, and [had] after the count of those
  /// that were like that before.
  Future<void> change(Iterable<String> ids, NpcBulkResult Function(List<NpcEntry> entries) edit, {required String step, required String done, required String had, Iterable<DocumentRef> also = const <DocumentRef>[]}) async {
    final List<NpcEntry> entries = await read(ids, also: also);
    if (entries.isEmpty) return;
    final NpcBulkResult result = edit(entries);
    if (result.changes.isNotEmpty) await _store.commit(documents: result.changes, label: step);
    tell(result, done: done, had: had);
  }

  /// The toast after a change of several.
  void tell(NpcBulkResult result, {required String done, required String had}) {
    final List<String> same = <String>[];
    final Map<String, List<String>> left = <String, List<String>>{};
    result.skipped.forEach((String id, String reason) => _asAsked(reason) ? same.add(id) : (left[reason] ??= <String>[]).add(_named(id)));
    final String text = <String>[
      if (result.changed > 0) '$done ${countOf(result.changed, 'NPC')}' else 'Nothing changed',
      if (same.isNotEmpty) '${same.length} $had',
      for (final MapEntry<String, List<String>> each in left.entries.take(3)) 'Left out ${namesLine(each.value)}: ${_plain(each.key)}',
    ].join('. ');
    result.changed > 0 ? editor.toasts.undoable(text) : editor.toasts.say(text, tone: WorkTone.warning);
  }

  /// The NPC was like that before.
  static bool _asAsked(String reason) =>
      reason.startsWith('Already tagged') || reason.startsWith('Not tagged') || reason.startsWith('Already lists') && !reason.endsWith('groups.') || reason.startsWith('Does not list') || reason.startsWith('Already in ') || reason.startsWith('Already spawned') || reason.startsWith('Already despawned') || RegExp(r'^(Has no \S+\.|\S+ is already (on|off)\.)$').hasMatch(reason);

  static final RegExp _module = RegExp(r'[a-z0-9_.-]+:[a-z0-9_/-]+');

  /// A reason of the checks without keys and folders of the disk.
  static String _plain(String reason) => reason.replaceAllMapped(_module, (Match key) => moduleName(key[0]!)).replaceAll(RegExp(r'\.$'), '');

  // Folders.

  Future<void> move(List<String> ids, String folder) async {
    final List<NpcEntry> entries = await read(ids);
    if (entries.isEmpty) return;
    final NpcBulkResult result = moveToFolder(entries, folder, _taken);
    final String place = folder.isEmpty ? 'out of its folder' : 'to $folder';
    if (result.changes.isNotEmpty) await _follow(result.changes, 'move ${countOf(result.changed, 'NPC')} $place');
    tell(result, done: folder.isEmpty ? 'Out of any folder now:' : 'Moved to $folder:', had: folder.isEmpty ? 'had none' : 'stood there');
  }

  /// Gives the folder [from] another path with everything in it. Answers why
  /// that is not possible, or null.
  Future<String?> moveFolder(String from, String to) async {
    if (to == from) return null;
    final List<String> inside = <String>[for (final String id in _taken) if (npcFolderWithin(npcFolderOf(id), from)) id];
    final List<NpcEntry> entries = await read(inside);
    // All of them move or none does.
    if (entries.length != inside.length) return 'Not all of its NPCs could be read';
    final NpcFolderEdit edit = renameNpcFolder(entries, from, to, _taken);
    if (edit.problem case final String problem) return folderWords(problem);
    await _follow(edit.changes, 'move folder $from to $to');
    editor.view.change(() {
      final Set<String> closed = editor.view.listState('npc').closedFolders;
      for (final String each in <String>[...closed]) {
        if (!npcFolderWithin(each, from)) continue;
        closed
          ..remove(each)
          ..add('$to${each.substring(from.length)}');
      }
    });
    editor.toasts.undoable('Moved $from to $to with ${countOf(edit.moved, 'NPC')}');
    return null;
  }

  /// A problem of a folder as a person reads it.
  static String folderWords(String problem) {
    if (problem.contains('expected the folder')) return 'Use lowercase letters, digits, _ and -, with / between folders, at most $npcMaxFolders deep';
    return problem.replaceAllMapped(RegExp(r'npcs/([a-z0-9_/-]*)'), (Match each) => each[1]!.replaceAll(RegExp(r'/$'), '')).replaceAll(RegExp(r'\.$'), '');
  }

  /// Writes moves. The open file and the picked rows go along to their new
  /// ids.
  Future<void> _follow(List<DocumentChange> changes, String step) async {
    final Map<String, String> moved = <String, String>{
      for (int at = 0; at + 1 < changes.length; at += 2) changes[at].id: changes[at + 1].id,
    };
    await _store.commit(documents: changes, label: step);
    final DocumentRoute? file = editor.file;
    if (file != null && file.kind == DocumentKind.npc) {
      if (moved[file.documentId] case final String next) editor.dropFile(DocumentRoute(file.workspaceId, file.kind, next, file.view, file.tab));
    }
    final Set<String> picked = editor.view.picked;
    if (picked.any(moved.containsKey)) editor.actions.pick(<String>{for (final String id in picked) moved[id] ?? id});
  }

  // Trait groups.

  Future<void> assign(Iterable<String> ids, String group, {required bool assign}) => change(
        ids,
        (List<NpcEntry> entries) => changeGroup(entries, workspaceGroups(_store.workspace?.documents ?? const <AnimusDocument>[]), group, NpcGroupTarget.ids(<String>{for (final NpcEntry each in entries) each.key}), assign: assign),
        step: '${assign ? 'assign' : 'unassign'} group $group',
        done: assign ? '$group added to' : '$group taken off',
        had: assign ? 'had it' : 'did not have it',
        also: <DocumentRef>[DocumentRef(DocumentKind.group, group)],
      );

  // Delete.

  Future<void> delete(List<String> ids) async {
    if (ids.length == 1) return editor.actions.delete(DocumentKind.npc, ids.single);
    await _store.commit(documents: <DocumentChange>[for (final String id in ids) DocumentChange(DocumentKind.npc, id, null)], label: 'delete ${countOf(ids.length, 'NPC')}');
    editor.actions.pick(const <String>{});
    if (ids.any((String id) => editor.openAs(DocumentKind.npc, id) != null)) editor.dropFile(null);
    editor.toasts.undoable('Deleted ${countOf(ids.length, 'NPC')}');
  }

  // The server.

  /// Whether NPCs can be spawned on the server from here.
  bool get canSpawn => editor.session?.connection.token?.has('spawn') ?? false;

  /// Spawns or despawns on the server at once. It says itself what became of
  /// it. NPCs that the server does not have yet are named and left out.
  Future<void> spawn(List<String> all, {required bool spawn}) async {
    final List<String> fresh = <String>[], ids = <String>[];
    for (final String id in all) {
      final DraftState draft = _store.libraryEntry(DocumentKind.npc, id)?.draft ?? DraftState.clean;
      (draft == DraftState.created || draft == DraftState.moved ? fresh : ids).add(id);
    }
    if (fresh.isNotEmpty) editor.toasts.say('Apply ${namesLine(fresh.map(_named).toList())} first', tone: WorkTone.warning);
    if (ids.isEmpty) return;
    if (!spawn && !await editor.questions.sure('Despawn ${ids.length == 1 ? _named(ids.single) : countOf(ids.length, 'NPC')} now?', text: ids.length == 1 ? 'It leaves the server at once.' : 'They leave the server at once.', main: 'Despawn', destructive: true)) {
      return;
    }
    final LiveSession? session = editor.session;
    if (session == null) return;
    if (!session.online) return editor.toasts.say('The server is not reachable. Try again once it is back', tone: WorkTone.warning);
    await session.spawnNpcs(ids, spawn: spawn);
  }
}
