import 'dart:async';

import '../logic/change_sets.dart';
import '../logic/gui/gui_json.dart';
import '../logic/npc/npc_paths.dart' show npcFolderOf;
import '../logic/npc/skin_edits.dart' show skinWearersOf;
import '../logic/offline/new_documents.dart';
import '../logic/page/connection_words.dart';
import '../logic/page/apply_blocks.dart';
import '../logic/page/compare_rows.dart' show discardOf;
import '../logic/page/file_names.dart';
import '../logic/plural.dart';
import '../logic/recording/rename_references.dart';
import '../logic/words.dart';
import '../model/animus_document.dart';
import '../model/display_name.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart';
import '../screens/cast/cast_rows.dart' show castOrder;
import '../services/server/connection_status.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/live_session.dart';
import '../state/save_state.dart';
import '../state/workspace_route.dart';
import 'package:arcane_ui/workbench.dart' show WorkTone;
import 'editor_scope.dart';
import 'editor_view.dart';
import 'library/file_list.dart' show fileOrder;
import 'workspace_actions.dart';

/// The width up to which the side column and the dock leave the page: the
/// phone layout.
const double phoneWidth = 760;

/// The width from which the dock stands beside the work.
const double dockWidth = 1080;

/// The box around the rows of the cast, which `B` goes to.
const String castListId = 'cast-list';

/// The field with the name of the workspace in Overview.
const String workspaceNameId = 'workspace-name';

/// The middle of the page, which "Skip to content" goes to.
const String contentId = 'content';

/// Kinds whose id a person picks. A skin goes by its content, and the
/// presets and the server behaviors are one file each.
bool canChangeId(DocumentKind kind) => kind != DocumentKind.skin && kind != DocumentKind.presets && kind != DocumentKind.serverBehaviors;

/// Kinds that can be duplicated: recordings are made in the game.
bool canDuplicate(DocumentKind kind) => canChangeId(kind) && kind != DocumentKind.recording;

/// What a person can do from more than one place, with its answer.
final class EditorActions with WorkspaceActions {
  EditorActions(this.editor);

  @override
  final Editor editor;

  EditorView get _view => editor.view;
  bool get _phone => editor.phone;

  // Places.

  void open(DocumentKind kind, String id, {String? tab, bool replace = false}) {
    final String? workspaceId = store.workspace?.id;
    if (workspaceId != null) editor.go(DocumentRoute(workspaceId, kind, id, ViewMode.visual, tab), replace: replace);
  }

  /// Opens the file and shows the field at [path], as problems and search do.
  void openAt(DocumentKind kind, String id, String path) {
    final DocumentRoute? file = editor.place == Place.file ? editor.file : null;
    if (file?.kind != kind || file?.documentId != id || file?.view == ViewMode.code) open(kind, id);
    editor.reveal.ask(kind, id, path);
  }

  void overview() {
    final String? workspaceId = store.workspace?.id;
    if (workspaceId != null) editor.go(WorkspaceRoute(workspaceId));
  }

  /// Turns the side column. On a phone the list is a page of its own.
  void showSide(SideTab tab, {LibraryList? list}) {
    final String? workspaceId = store.workspace?.id;
    if (workspaceId == null) return;
    if (_phone && editor.atList) {
      editor.go(switch (tab) {
        SideTab.npcs => NpcListRoute(workspaceId),
        SideTab.server => SyncRoute(workspaceId),
        SideTab.library when list != null => KindListRoute(workspaceId, list.kind, conversations: list.conversations),
        SideTab.library => editor.route,
      });
      if (tab != SideTab.library || list != null) return;
    }
    _view.change(() {
      _view.side = tab;
      if (tab == SideTab.library) _view.list = list;
      _view.sideOpen = true;
      if (_phone) _view.sideDrawer = true;
    });
  }

  /// Turns to the NPCs with the keyboard on the open one, else on the first
  /// in sight.
  void focusCast() {
    showSide(SideTab.npcs);
    _view.change(() => _view.focusesCast = true);
  }

  /// Goes to the name of a workspace of this browser, which Overview has.
  void renameWorkspace() {
    overview();
    editor.window.afterBuild(() => editor.window.focus(workspaceNameId));
  }

  /// Picks NPCs in the list. From two on the middle shows what they share; on
  /// a phone only when [showPicked] asks for it, as the list is the page there.
  void pick(Set<String> ids) => _view.change(() {
        _view.picked = ids;
        if (ids.length < 2) _view.showsPicked = false;
      });

  void showPicked() => _view.change(() => _view.showsPicked = true);

  /// The Server tab, where what stops Apply is listed.
  void showServer() => showSide(SideTab.server);

  /// The page of a file's list, which is where Back leads on a phone.
  void showList(DocumentKind kind) {
    final String? workspaceId = store.workspace?.id;
    if (workspaceId != null) editor.go(kind == DocumentKind.npc ? NpcListRoute(workspaceId) : KindListRoute(workspaceId, kind));
  }

  void toggleSide() => _view.change(() {
        if (_phone) {
          _view.sideDrawer = !_view.sideDrawer;
        } else {
          _view.sideOpen = !_view.sideOpen;
        }
      });

  void toggleDock() {
    if (!editor.docks) return;
    _view.change(() {
      if (editor.narrow) {
        _view.dockDrawer = !_view.dockDrawer;
      } else {
        _view.dockOpen = !_view.dockOpen;
      }
    });
  }

  /// Turns the dock of the open file to [tab] and shows it. On a phone the
  /// tab stands among those of the file.
  void showDock(String tab) {
    final DocumentRoute? file = editor.file;
    if (file == null) return;
    if (_phone) {
      // The tabs of the dock stand where the code would.
      editor.go(file.withTab(tab).withView(ViewMode.visual), replace: true);
      return;
    }
    _view.change(() {
      _view.dockTabs[file.kind] = tab;
      if (editor.narrow) {
        _view.dockDrawer = true;
      } else {
        _view.dockOpen = true;
      }
    });
  }

  /// Leaves the file for the one before it.
  void back() {
    final DocumentRoute? before = editor.before;
    if (before != null) editor.go(before);
  }

  // Files.

  /// What the lists call a file. An NPC that the workspace does not have goes
  /// by its id: a name of its own is not known.
  String nameOf(DocumentKind kind, String id) => store.libraryEntry(kind, id)?.name ?? (kind == DocumentKind.npc ? id : displayName(kind, id, null));

  /// Opens the New dialog over the page.
  void newFile([NewFile start = const NewFile()]) => _view.change(() => _view.newFile = start);

  /// The New dialog closed without a file.
  void closeNewFile() {
    if (editor.route is NewDocumentRoute) {
      editor.leaveNewFile();
    } else {
      _view.change(() => _view.newFile = null);
    }
  }

  /// The New dialog made a file: it goes to the picker that asked, or opens.
  void created(DocumentKind kind, String id) {
    final void Function(DocumentKind kind, String id)? taker = _view.newFile?.onCreated;
    final bool routed = editor.route is NewDocumentRoute;
    final String name = nameOf(kind, id);
    _view.newFile = null;
    if (taker == null) {
      open(kind, id, replace: routed);
      editor.focusName();
      toasts.say('Created $name');
    } else {
      editor.changed();
      taker(kind, id);
      toasts.say('Created $name', act: 'Open', onAct: () => open(kind, id));
    }
  }

  /// Deletes a file at once; the toast brings it back.
  Future<void> delete(DocumentKind kind, String id) async {
    final String name = nameOf(kind, id);
    final int wearers = kind == DocumentKind.skin ? skinWearersOf(store.workspace?.documents ?? const <AnimusDocument>[])[id]?.length ?? 0 : 0;
    final String? next = editor.openAs(kind, id) == null ? null : _neighbor(kind, id);
    await store.commit(documents: <DocumentChange>[DocumentChange(kind, id, null)], label: 'delete $name');
    // A person may have gone to another file while it was stored.
    if (editor.openAs(kind, id) case final DocumentRoute file) editor.dropFile(next == null ? null : DocumentRoute(file.workspaceId, kind, next));
    toasts.undoable(wearers == 0 ? 'Deleted $name' : 'Deleted a skin that ${countOf(wearers, 'NPC')} ${wearers == 1 ? 'wears' : 'wear'}');
  }

  /// The file after [id] as its list shows them, else the one before it. An
  /// NPC of the same folder comes first.
  String? _neighbor(DocumentKind kind, String id) {
    final List<LibraryEntry> shown = kind == DocumentKind.npc ? castOrder(store.library(kind), _view.listState('npc')) : fileOrder(editor, store.libraryEntry(kind, id));
    final List<LibraryEntry> rows = shown.any((LibraryEntry row) => row.id == id) ? shown : store.library(kind);
    final int at = rows.indexWhere((LibraryEntry row) => row.id == id);
    bool stands(LibraryEntry row) => row.id != id && row.draft != DraftState.deleted;
    String? near(bool Function(LibraryEntry row) takes) => (rows.skip(at + 1).where(takes).firstOrNull ?? rows.take(at < 0 ? 0 : at).toList().reversed.where(takes).firstOrNull)?.id;
    final String? beside = kind == DocumentKind.npc ? near((LibraryEntry row) => stands(row) && npcFolderOf(row.id) == npcFolderOf(id)) : null;
    return beside ?? near(stands);
  }

  /// Opens the New dialog with a copy of the file filled in.
  void duplicate(AnimusDocument document) => newFile(NewFile(kind: document.kind, copyOf: document));

  /// Gives a file another id and takes the places along that name it.
  /// Answers why that is not possible, or null.
  Future<String?> changeId(DocumentKind kind, String id, String next) async {
    if (next == id) return null;
    await store.settledWorkspace();
    final AnimusDocument? document = store.document(kind, id);
    if (document == null) return 'This file is not in the workspace.';
    final String? refused = idProblem(kind, next);
    if (refused != null) return refused;
    final List<DocumentChange> changes = renamed(document, next);
    final String name = nameOf(kind, id);
    await store.commit(documents: changes, label: 'rename $name');
    if (editor.openAs(kind, id) case final DocumentRoute file) editor.dropFile(DocumentRoute(file.workspaceId, kind, next, file.view, file.tab));
    final int places = changes.length - 2;
    toasts.undoable(places == 0 ? 'Renamed $name' : 'Renamed $name and ${countOf(places, 'place')} that ${places == 1 ? 'names' : 'name'} it');
    return null;
  }

  /// The edits that give [document] the id [next].
  List<DocumentChange> renamed(AnimusDocument document, String next) {
    final DocumentKind kind = document.kind;
    final Object? json = document.json;
    final String source = json is JsonMap ? prettyJson(rewriteIdentity(kind, json, next, fresh: false)) : document.source;
    return <DocumentChange>[
      DocumentChange(kind, document.id, null),
      DocumentChange(kind, next, source, path: pathFor(document, next)),
      for (final AnimusDocument other in store.workspace!.documents)
        if (other.json case final JsonMap value)
          if (_renamed(kind, document.id, next, other.kind, value) case final JsonMap changed) DocumentChange(other.kind, other.id, prettyJson(changed)),
    ];
  }

  /// Renames a file that goes by its id, from the name somebody typed.
  Future<void> renameFile(DocumentKind kind, String id, String name) async {
    final String? refused = await changeId(kind, id, idWithName(id, name));
    if (refused != null) toasts.say('Not renamed: $refused', tone: WorkTone.warning);
  }

  /// Why a new file of [kind] cannot take [id], or null.
  String? idProblem(DocumentKind kind, String id) {
    if (!validDocumentId(kind, id)) return 'Use ${idHint(kind)}.';
    return store.document(kind, id) == null && store.libraryEntry(kind, id) == null ? null : '$id is taken.';
  }

  JsonMap? _renamed(DocumentKind kind, String id, String next, DocumentKind other, JsonMap value) {
    if (kind == DocumentKind.behavior && other == DocumentKind.npc && asList(value['behaviors']).contains(id)) {
      return <String, Object?>{
        ...value,
        'behaviors': <Object?>[for (final Object? each in asList(value['behaviors'])) each == id ? next : each],
      };
    }
    if (kind == DocumentKind.rig && other == DocumentKind.animation && value['rig'] == id) return <String, Object?>{...value, 'rig': next};
    if (kind == DocumentKind.rig && other == DocumentKind.npc && asMap(value['rig'])['id'] == id) {
      return <String, Object?>{
        ...value,
        'rig': <String, Object?>{...asMap(value['rig']), 'id': next},
      };
    }
    return renamedReferences(kind, id, next, other, value);
  }

  /// Where [document] goes with the id [id]: a behavior inside a pack stays in
  /// the folder of its pack.
  String pathFor(AnimusDocument document, String id) {
    final int behaviors = document.path.indexOf('/behaviors/');
    if (document.kind == DocumentKind.behavior && document.path.startsWith('packs/') && behaviors > 0) {
      final int colon = id.indexOf(':');
      return '${document.path.substring(0, behaviors)}/behaviors/${id.substring(0, colon)}/${id.substring(colon + 1)}.json';
    }
    return newDocumentPath(document.kind, id);
  }

  /// The edit that puts a file back as the server has it; null when it does
  /// not differ or the copy of the server is not here.
  List<DocumentChange>? discardable(DocumentKind kind, String id) {
    final LiveSession? session = editor.session;
    final ServerBinding? binding = session?.binding;
    if (session == null || binding == null) return null;
    final DraftChange? draft = session.drafts.where((DraftChange each) => each.kind == kind && each.id == id).firstOrNull;
    return draft == null ? null : discardOf(draft, binding);
  }

  Future<void> discard(DocumentKind kind, String id) async {
    final List<DocumentChange>? changes = discardable(kind, id);
    if (changes == null || changes.isEmpty) return;
    final String name = nameOf(kind, id);
    await store.commit(documents: changes, label: 'discard $name');
    final DocumentRoute? file = editor.openAs(kind, id);
    if (file != null && store.document(kind, id) == null) {
      final String? origin = changes.where((DocumentChange each) => each.kind == kind && each.id != id).firstOrNull?.id;
      editor.dropFile(origin == null ? editor.before : DocumentRoute(file.workspaceId, kind, origin));
    }
    toasts.undoable('Discarded the changes of $name');
  }

  Future<void> copyText(String text, String said) async {
    if (await editor.window.copy(text)) {
      toasts.say(said);
    } else {
      toasts.say('Not copied: the browser did not allow it', tone: WorkTone.problem);
    }
  }

  // History.

  /// Answers what went back, or null when there was nothing.
  Future<HistoryMove?> undo() async => _travelled(await _travel(store.undo), 'Undone', 'Redo', redo);

  Future<HistoryMove?> redo() async => _travelled(await _travel(store.redo), 'Redone', 'Undo', undo);

  /// Follows the open file when the step gives it another id or removes it,
  /// and goes back to one that went while it was open.
  Future<HistoryMove?> _travel(Future<HistoryMove?> Function() step) async {
    final DocumentRoute? file = editor.file;
    final Set<String> before = _keys();
    final HistoryMove? move = await step();
    if (move == null || move.refused != null) return move;
    if (identical(editor.file, file)) _follow(file, before);
    // What had the focus may have gone with the step.
    editor.keepFocus(const <String>[fileNameId, contentId]);
    return move;
  }

  void _follow(DocumentRoute? file, Set<String> before) {
    final Set<String> arrived = _keys().difference(before);
    final DocumentRoute? back = <DocumentRoute>[for (final String key in arrived) ?editor.takeLeft(key)].firstOrNull;
    final bool gone = file != null && before.contains(documentKey(file.kind, file.documentId)) && store.document(file.kind, file.documentId) == null;
    if (!gone) {
      if (back != null) editor.go(back);
      return;
    }
    final List<String> alike = <String>[
      for (final String key in arrived)
        if (parseDocumentKey(key) case (final DocumentKind kind, final String id) when kind == file.kind) id,
    ];
    if (editor.route is DocumentRoute) editor.dropFile(back ?? (alike.length == 1 ? DocumentRoute(file.workspaceId, file.kind, alike.single, file.view, file.tab) : editor.before));
  }

  Set<String> _keys() => <String>{for (final AnimusDocument document in store.workspace?.documents ?? const <AnimusDocument>[]) documentKey(document.kind, document.id)};

  HistoryMove? _travelled(HistoryMove? move, String said, String act, Future<HistoryMove?> Function() reverse) {
    if (move == null) return null;
    if (move.refused case final String refused) {
      toasts.say(refused, tone: WorkTone.warning);
    } else {
      toasts.say('$said: ${capital(move.label)}', act: act, onAct: () => unawaited(reverse()));
    }
    return move;
  }

  // Apply.

  /// `Mod+S`: sends to the server, or says that this browser has it.
  Future<void> save() async {
    if (store.workspace == null) return;
    if (store.workspace!.server != null) return apply();
    if (store.hasUnsavedEdit) {
      await store.saveAgain();
    } else {
      editor.moments.flash();
    }
  }

  /// Sends every change to the server as one, with the change note of the
  /// Server tab. In Simple the server checks them first. What stops it opens
  /// the Server tab.
  Future<void> apply() async {
    final String note = _view.changeNote.trim();
    final String? message = note.isEmpty ? null : note;
    final LiveSession? session = editor.session;
    if (session == null || session.busy != null) return;
    if (session.drafts.isEmpty) {
      toasts.say('Nothing to apply');
      return;
    }
    if (applyRests case final String rests) {
      toasts.say('${session.waiting ? rests : 'Not connected'}. ${session.drafts.length == 1 ? 'The change waits' : 'The changes wait'} here', tone: WorkTone.warning);
      return;
    }
    editor.moments.askedApply = true;
    if (applyBlockedOf(session) != null) {
      _notApplied(session);
      return;
    }
    toasts.dismiss();
    if (_view.advanced) {
      await session.apply(message: message);
    } else if (await applyChecked(session, message: message) == ApplyOutcome.blocked) {
      _notApplied(session);
    }
    // The button that was pressed rests until the next change.
    editor.restFocus();
    final SaveState state = session.saveState;
    if (state.phase != SavePhase.applied) return;
    _view.change(() => _view.changeNote = '');
    final String? changeId = session.undoableChange;
    final AppliedChange? change = session.binding?.history.where((AppliedChange each) => each.changeId == changeId).firstOrNull;
    toasts.say(
      'Applied ${countOf(state.count, 'file')}',
      tone: WorkTone.success,
      act: change == null ? null : 'Undo on the server',
      onAct: change == null ? null : () => unawaited(undoOnServer(change)),
    );
  }

  /// Answers a press that sent nothing, and shows what stops it.
  void _notApplied(LiveSession session) {
    final List<String> both = <String>{...session.stale, ...session.conflicts.keys}.toList();
    final ({int problems, int serverChanged, int commands}) blocks = applyBlocks(session);
    showServer();
    if (both.firstOrNull case final String key) {
      final (DocumentKind, String)? file = parseDocumentKey(key);
      toasts.say(
        'Not applied. ${both.length == 1 && file != null ? nameOf(file.$1, file.$2) : countOf(both.length, 'file')} changed on the server too',
        tone: WorkTone.warning,
        act: 'Compare',
        onAct: () => editor.compare(key),
      );
    } else {
      final int count = blocks.problems > 0 ? blocks.problems : blocks.commands;
      toasts.say('Not applied. ${countOf(count, 'file')} ${blocks.problems > 0 ? '${count == 1 ? 'has' : 'have'} problems' : '${count == 1 ? 'needs' : 'need'} the permission Run commands'}', tone: WorkTone.warning);
    }
  }

  /// Why Apply rests, or null while it can be pressed.
  String? get applyRests {
    final LiveSession? session = editor.session;
    if (session == null) return 'Not paired';
    if (session.busy == 'Applying' || session.busy == 'Undoing') return 'Applying';
    if (session.waiting) return 'Another tab edits this server';
    final ConnectionStatus status = session.connection.status;
    return status.online ? null : serverState(status).$1;
  }

  /// Takes an apply back on the server, after asking.
  Future<void> undoOnServer(AppliedChange change) async {
    final LiveSession? session = editor.session;
    if (session == null) return;
    final int count = change.documents.length;
    final bool yes = await editor.questions.sure(
      'Undo this apply on the server?',
      text: '${countOf(count, 'file')} ${count == 1 ? 'goes' : 'go'} back. Nothing is written when one of them was edited since.',
      main: 'Undo on the server',
      destructive: true,
    );
    // The button may have been in a toast.
    editor.restFocus();
    if (!yes) return;
    await session.undo(change.changeId);
    final SaveState state = session.saveState;
    if (state.phase == SavePhase.undone) toasts.say('Undid ${countOf(state.count, 'file')} on the server', tone: WorkTone.success);
  }

  /// Runs [act] again when the browser refused to store an edit.
  Future<void> saveAgain() async {
    await store.saveAgain();
    if (!store.hasUnsavedEdit) editor.moments.flash();
  }
}
