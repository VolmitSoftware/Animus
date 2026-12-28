import 'dart:async';

import '../logic/page/reminders.dart';
import '../logic/page/save_line.dart';
import '../logic/page/apply_blocks.dart';
import '../logic/change_sets.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart';
import '../services/server/connection_status.dart';
import '../services/server/relay_limits.dart';
import '../state/document_loader.dart';
import '../state/editor_store.dart';
import '../state/live_session.dart';
import '../state/save_state.dart';
import 'editor_view.dart';

/// What takes time to become news: a connection that stays away, an edit
/// that is stored slowly, an apply that has just gone through. Turns the
/// stores into the plain facts behind the strip and the footer.
final class Moments {
  Moments(this.store, this.view, this._changed);

  final EditorStore store;
  final EditorView view;
  final void Function() _changed;

  bool _saving = false, _stored = false, _lost = false, _quiet = false, _news = false;
  Timer? _slow, _flash, _away, _calm, _old;
  int _edits = -1;
  SaveState? _last;
  LiveSession? _session;

  /// Apply was pressed while something stops it, so the strip says so now.
  bool askedApply = false;

  /// Looks at the stores after each change of them.
  void look(LiveSession? session) {
    _lookAtSaving();
    if (!identical(session, _session)) {
      _session = session;
      _away?.cancel();
      _away = null;
      _lost = false;
      _last = null;
      askedApply = false;
    }
    if (store.editCount != _edits) {
      final bool first = _edits < 0;
      _edits = store.editCount;
      _calm?.cancel();
      _quiet = first;
      if (!first) _calm = Timer(blockedGrace, () => _turn(() => _quiet = true));
    }
    if (session == null) return;
    switch (session.connection.status.phase) {
      case ConnectionPhase.offline || ConnectionPhase.reconnecting:
        _away ??= Timer(offlineGrace, () => _turn(() => _lost = true));
      case ConnectionPhase.connecting:
        break;
      case ConnectionPhase.online || ConnectionPhase.needsPairing || ConnectionPhase.refused:
        _away?.cancel();
        _away = null;
        _lost = false;
    }
    final SaveState state = session.saveState;
    if (state != _last) {
      _last = state;
      _old?.cancel();
      _news = state.phase == SavePhase.applied || state.phase == SavePhase.undone;
      if (_news) _old = Timer(const Duration(seconds: 4), () => _turn(() => _news = false));
      if (state.count == 0) askedApply = false;
    }
  }

  void _turn(void Function() change) {
    change();
    _changed();
  }

  /// "Saving" shows only when it takes longer than a blink.
  void _lookAtSaving() {
    if (!store.saving) {
      _slow?.cancel();
      _slow = null;
      _saving = false;
      return;
    }
    if (_slow != null) return;
    _slow = Timer(const Duration(milliseconds: 150), () {
      if (store.saving) _turn(() => _saving = true);
    });
    unawaited(_untilSaved());
  }

  /// What is typed while an edit is written waits behind it.
  Future<void> _untilSaved() async {
    while (store.saving) {
      await store.settled();
    }
    _slow?.cancel();
    _slow = null;
    if (_saving) _turn(() => _saving = false);
  }

  /// Somebody asked to save what is saved already.
  void flash() {
    _flash?.cancel();
    _flash = Timer(const Duration(milliseconds: 1600), () => _turn(() => _stored = false));
    _turn(() => _stored = true);
  }

  /// The quiet state of the open workspace, for the footer.
  SaveLine? line(LiveSession? session) {
    if (store.workspace == null) return null;
    if (store.workspace!.server == null || session == null) return browserSaveLine(unsaved: store.hasUnsavedEdit, saving: _saving, stored: _stored);
    final SaveState state = session.saveState;
    final int changes = session.drafts.length;
    final LoadProgress? loading = session.loading;
    final bool reads = loading != null && loading.running && loading.total > 1;
    return serverSaveLine(
      changes: changes,
      unsaved: store.hasUnsavedEdit,
      work: state.phase == SavePhase.applying ? (session.busy == 'Undoing' ? 'Undoing' : applyingLine(changes)) : null,
      applied: _news && state.phase == SavePhase.applied ? state.count : null,
      undone: _news && state.phase == SavePhase.undone ? state.count : null,
      read: reads ? loading.done : 0,
      reading: reads ? loading.total : 0,
    );
  }

  Object? _blocksFor;
  ({int problems, int serverChanged, int commands}) _blocks = (problems: 0, serverChanged: 0, commands: 0);

  /// What stops Apply. Counting reads every changed file, so it is kept
  /// until one of them moves.
  ({int problems, int serverChanged, int commands}) blocks(LiveSession session) {
    final Object now = (identityHashCode(session.drafts), session.stale.length, session.conflicts.length, session.libraryVersion, store.libraryRevision, identityHashCode(session.lookups), session.connection.token?.tokenId);
    if (now != _blocksFor) {
      _blocksFor = now;
      _blocks = applyBlocks(session);
    }
    return _blocks;
  }

  NamedFile _named(String key) {
    final (DocumentKind kind, String id) = parseDocumentKey(key) ?? (DocumentKind.npc, key);
    return (key: key, name: store.libraryEntry(kind, id)?.name ?? id);
  }

  /// The facts of this moment.
  EditorFacts facts(LiveSession? session, {required bool atStart}) {
    final bool replaced = store.problem == reloadedFromOtherTab;
    final String? unsavedReason = store.unsavedReason;
    final EditorFacts here = EditorFacts(
      workspace: store.workspace?.name,
      persistent: store.persistent,
      unsaved: store.hasUnsavedEdit,
      storageFull: unsavedReason == storageFullReason,
      unsavedReason: unsavedReason,
      leftUnsaved: store.leftUnsaved?.name,
      replaced: replaced,
      codeUnused: <NamedFile>[for (final String key in store.codeDrafts) _named(key)],
      nothingOpened: atStart ? view.nothingOpened : null,
      importOpen: view.openImport != null,
      link: store.heldByAnotherTab ? LinkState.otherTab : LinkState.fine,
    );
    if (session == null || store.workspace?.server == null) return here;
    final ConnectionStatus status = session.connection.status;
    final SaveState state = session.saveState;
    final ({int problems, int serverChanged, int commands}) stops = blocks(session);
    final bool tooLarge = state.phase == SavePhase.failed && state.reason == relayFailure;
    return EditorFacts(
      workspace: here.workspace,
      server: here.workspace,
      persistent: here.persistent,
      unsaved: here.unsaved,
      storageFull: here.storageFull,
      unsavedReason: here.unsavedReason,
      leftUnsaved: here.leftUnsaved,
      replaced: here.replaced,
      codeUnused: here.codeUnused,
      importOpen: here.importOpen,
      link: session.waiting
          ? LinkState.otherTab
          : switch (status.phase) {
              ConnectionPhase.needsPairing => LinkState.pairingEnded,
              ConnectionPhase.refused => LinkState.refused,
              ConnectionPhase.offline when _lost && !status.probed => LinkState.disconnected,
              _ when _lost => LinkState.offline,
              _ => LinkState.fine,
            },
      linkProblem: status.message,
      changes: session.drafts.length,
      unanswered: (session.binding?.pending.isNotEmpty ?? false) && session.busy != 'Applying' && session.busy != 'Undoing',
      checkFailed: session.pendingProblem != null,
      applyFailure: state.phase == SavePhase.failed ? state.reason : null,
      applyCanRepeat: state.retry && stops.problems + stops.serverChanged + stops.commands == 0,
      tooLarge: tooLarge ? _oversized(session) : const <NamedFile>[],
      bothChanged: <NamedFile>[for (final String key in <String>{...session.stale, ...session.conflicts.keys}) _named(key)],
      broken: stops.problems,
      commands: stops.commands,
      tellsBlocked: askedApply || _quiet,
      notLoaded: session.loadReport?.failed.length ?? 0,
      listProblem: session.catalogLoaded ? null : session.catalogProblem?.cause,
    );
  }

  /// The files that do not fit through the relay by themselves, or all of
  /// them when only their sum is too much.
  List<NamedFile> _oversized(LiveSession session) {
    final List<DraftChange> alone = <DraftChange>[
      for (final DraftChange draft in session.drafts)
        if (!fitsRelayFrame(<String, Object?>{'documents': <Object?>[draft.change]})) draft,
    ];
    return <NamedFile>[for (final DraftChange draft in alone.isEmpty ? session.drafts : alone) _named(draft.key)];
  }

  void dispose() {
    for (final Timer? timer in <Timer?>[_slow, _flash, _away, _calm, _old]) {
      timer?.cancel();
    }
  }
}
