import 'dart:async';

import 'package:arcane_ui/workbench.dart' show WorkAnswer, WorkQuestion;

import '../../frame/editor_scope.dart';
import '../../logic/offline/sync_plan.dart';
import '../../logic/page/save_line.dart' show clock;
import '../../logic/page/send_plan.dart';
import '../../logic/plural.dart';
import '../../logic/skin_label.dart';
import '../../model/animus_document.dart';
import '../../model/display_name.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../model/server_binding.dart' show documentKey;
import '../../services/server/connection_status.dart';
import '../../services/server/server_profiles.dart';
import '../../state/catalog_entry.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart' show LibraryEntry;
import '../../state/live_session.dart' show staleServerDiagnosticsDropped;
import '../../state/workspace_sync.dart';

enum DeskSide { send, get }

/// One file that the workspace and the server do not both have alike, or do.
typedef DeskRow = ({String key, DocumentKind kind, String id, String name, SyncState state, DocumentSummary look});

/// A workspace of this browser against a paired server: what differs, what is
/// ticked, and sending and getting it. It stays as long as the workspace is
/// open, so that a look at a file does not compare everything again.
final class SyncDesk {
  SyncDesk._(this._editor, this.workspaceId) : _session = _editor.store.workspaceSession;

  static final Expando<SyncDesk> _desks = Expando<SyncDesk>('sync desk');

  /// The desk of the open workspace.
  static SyncDesk of(Editor editor) {
    final String id = editor.store.workspace!.id;
    final SyncDesk? kept = _desks[editor];
    if (kept != null && kept.workspaceId == id && kept._session == editor.store.workspaceSession) return kept;
    return _desks[editor] = SyncDesk._(editor, id);
  }

  final Editor _editor;
  final String workspaceId;
  final int _session;

  /// Grows with every change here, for the parts that follow the desk.
  int revision = 0;

  String? _serverId;
  DeskSide side = DeskSide.send;

  /// What runs now, such as "Comparing". Everything else waits for it.
  String? busy;
  String? failure, result;

  PushPlan? _plan;
  List<CatalogEntry> _listed = const <CatalogEntry>[];
  String? _planFor;

  /// What happens to files that both sides have, by side.
  final Map<DeskSide, bool> _overwrites = <DeskSide, bool>{};

  /// Files that were ticked or left out one by one, by side.
  final Map<DeskSide, Map<String, bool>> _ticks = <DeskSide, Map<String, bool>>{DeskSide.send: <String, bool>{}, DeskSide.get: <String, bool>{}};

  /// What the server found in the last files that were sent, by key, and what
  /// they held then.
  Map<String, List<Diagnostic>> _found = const <String, List<Diagnostic>>{};
  Map<String, Object?> _sent = const <String, Object?>{};

  /// What is left of it for a file as it is now.
  final Map<String, (AnimusDocument, List<Diagnostic>)> _left = <String, (AnimusDocument, List<Diagnostic>)>{};

  void _note(Map<String, List<Diagnostic>> found) {
    _found = found;
    _sent = <String, Object?>{for (final String key in found.keys) key: entry(key)?.document.json};
    _left.clear();
  }

  /// What the server found in [document], as long as nobody has changed the
  /// value since: the server has not seen the new one.
  List<Diagnostic> problemsOf(AnimusDocument document) {
    final String key = documentKey(document.kind, document.id);
    final List<Diagnostic>? found = _found[key];
    if (found == null) return const <Diagnostic>[];
    final (AnimusDocument, List<Diagnostic>)? kept = _left[key];
    if (kept != null && identical(kept.$1, document)) return kept.$2;
    final List<Diagnostic> left = staleServerDiagnosticsDropped(found, _sent[key], document.json);
    _left[key] = (document, left);
    return left;
  }

  /// [problemsOf] every file that the server found something in, by key.
  Map<String, List<Diagnostic>> get problems => <String, List<Diagnostic>>{
        for (final String key in _found.keys)
          if (_editor.store.workspace?.byKey[key] case final AnimusDocument document)
            if (problemsOf(document) case final List<Diagnostic> left when left.isNotEmpty) key: left,
      };

  /// [problemsOf] a file of the open workspace, for the report of the file.
  static List<Diagnostic> foundIn(Editor editor, AnimusDocument document) {
    final SyncDesk? desk = _desks[editor];
    return desk != null && desk._open ? desk.problemsOf(document) : const <Diagnostic>[];
  }

  String note = '';
  String? _askedPending, _connected;

  ServerProfile? get server {
    final List<ServerProfile> servers = _editor.hub.servers;
    return servers.where((ServerProfile each) => each.id == _serverId).firstOrNull ?? servers.firstOrNull;
  }

  /// The live connection. What Start asks of a server is no connection.
  ConnectionStatus? get link => switch (server) {
        final ServerProfile server => _editor.hub.connection(server.id).status,
        null => null,
      };

  bool get _open => identical(_desks[_editor], this) && _editor.store.workspace?.id == workspaceId;

  void _change(void Function() edit) {
    edit();
    revision++;
    _editor.changed();
  }

  void choose(String serverId) => _change(() {
        _serverId = serverId;
        _plan = null;
        _planFor = null;
        _askedPending = null;
        _note(const <String, List<Diagnostic>>{});
        for (final Map<String, bool> ticks in _ticks.values) {
          ticks.clear();
        }
        failure = result = null;
      });

  void turn(DeskSide next) => _change(() {
        side = next;
        failure = result = null;
      });

  void write(String next) => _change(() => note = next);

  bool get overwrites => _overwrites[side] ?? false;

  set overwrites(bool next) => _change(() {
        _overwrites[side] = next;
        // One rule for all of them is meant for those that were ticked before
        // as well.
        for (final DeskRow row in rows) {
          if (row.state == SyncState.conflict) _ticks[side]!.remove(row.key);
        }
      });

  PushPlan? get plan => _planFor != null && _planFor == server?.id ? _plan : null;

  PushEntry? entry(String key) => plan?.entries.where((PushEntry each) => each.key == key).firstOrNull;

  /// Whether the workspace moved on since the last compare.
  bool get outdated => plan != null && !identical(_compared, _editor.store.workspace?.documents);
  Object? _compared;

  // The rows.

  (PushPlan, DeskSide, List<DeskRow>)? _rows;

  List<DeskRow> get rows {
    final PushPlan? plan = this.plan;
    if (plan == null) return const <DeskRow>[];
    if (_rows case (final PushPlan of, final DeskSide at, final List<DeskRow> rows) when identical(of, plan) && at == side) return rows;
    final List<DeskRow> rows = <DeskRow>[
      for (final PushEntry each in plan.entries)
        if (side == DeskSide.send || each.state != SyncState.added) _local(each),
      if (side == DeskSide.get)
        for (final CatalogEntry each in _missing(plan)) (key: each.key, kind: each.kind, id: each.id, name: _nameThere(each), state: SyncState.added, look: each.summary),
    ]..sort((DeskRow a, DeskRow b) {
        final int by = _order(a.state).compareTo(_order(b.state));
        return by != 0 ? by : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    _rows = (plan, side, rows);
    return rows;
  }

  static int _order(SyncState state) => switch (state) {
        SyncState.added => 0,
        SyncState.conflict => 1,
        SyncState.same => 2,
      };

  DeskRow _local(PushEntry entry) {
    final AnimusDocument document = entry.document;
    final LibraryEntry? here = _editor.store.libraryEntry(document.kind, document.id);
    final DocumentSummary look = here?.summary ?? summarizeDocument(document.kind, document.id, document.json);
    return (key: entry.key, kind: document.kind, id: document.id, name: here?.name ?? displayName(document.kind, document.id, look.name), state: entry.state, look: look);
  }

  /// A skin of the server goes by the NPCs there that wear it.
  String _nameThere(CatalogEntry entry) => entry.kind == DocumentKind.skin
      ? skinLabel(entry.id, wornBy: <String>[
          for (final CatalogEntry each in _listed)
            if (each.kind == DocumentKind.npc && each.summary.skin == entry.id) displayName(each.kind, each.id, each.summary.name),
        ])
      : displayName(entry.kind, entry.id, entry.summary.name);

  Iterable<CatalogEntry> _missing(PushPlan plan) {
    final Set<String> here = <String>{for (final PushEntry each in plan.entries) each.key};
    return _listed.where((CatalogEntry each) => !here.contains(each.key));
  }

  /// "2 new, 1 changed, 9 same", "5 not here, 1 different, 9 same".
  String? get line {
    final PushPlan? plan = this.plan;
    if (plan == null) return null;
    if (side == DeskSide.send) return compareLine(plan);
    return '${_missing(plan).length} not here, ${plan.where(SyncState.conflict).length} different, ${plan.where(SyncState.same).length} same';
  }

  /// Whether a tick can send or get the file at all.
  bool canTick(DeskRow row) => row.state != SyncState.same && (side == DeskSide.get || entry(row.key)?.problem == null);

  /// The files that go with the next press.
  Set<String> get ticked => <String>{
        for (final DeskRow row in rows)
          if (canTick(row) && (_ticks[side]![row.key] ?? (row.state == SyncState.added || overwrites))) row.key,
      };

  set ticked(Set<String> next) => _change(() {
        for (final DeskRow row in rows) {
          if (canTick(row)) _ticks[side]![row.key] = next.contains(row.key);
        }
      });

  void tick(String key, {required bool on}) => _change(() => _ticks[side]![key] = on);

  // The work.

  WorkspaceSync? get _sync => switch (server) {
        final ServerProfile server => WorkspaceSync(
            store: _editor.store,
            workspaceId: workspaceId,
            connection: _editor.hub.connection(server.id),
            records: _editor.hub.profiles.local,
            targetIsCurrent: () => _open && this.server?.id == server.id,
          ),
        null => null,
      };

  /// A send went out and nobody knows what became of it.
  bool get unanswered => _sync?.pending != null;

  /// Connects, asks after a send without an answer, and compares, each as soon
  /// as it can. Runs while the tab shows.
  void follow() {
    final ServerProfile? server = this.server;
    if (server == null || busy != null || !_open) return;
    final ConnectionStatus link = this.link!;
    if (link.phase == ConnectionPhase.offline && _connected != server.id && _editor.hub.hasToken(server.id)) {
      _connected = server.id;
      unawaited(_editor.hub.connect(server.id));
      return;
    }
    if (!link.online) return;
    if (_askedPending != server.id && unanswered) {
      _askedPending = server.id;
      unawaited(checkPending());
    } else if (_planFor != server.id && failure == null) {
      unawaited(compare());
    }
  }

  Future<void> _run(String label, Future<void> Function(WorkspaceSync sync) work) async {
    final WorkspaceSync? sync = _sync;
    if (sync == null || busy != null || !sync.active) return;
    _change(() {
      busy = label;
      failure = null;
    });
    String? refused;
    try {
      await work(sync);
    } on SyncFailure catch (failed) {
      refused = _words(failed.message);
    } on Object catch (failed) {
      refused = 'Something went wrong: $failed';
    }
    _change(() {
      busy = null;
      if (refused != null && sync.active) failure = refused;
    });
  }

  static String _words(String message) => plainSyncProblem(message).replaceAll('earlier apply', 'last send').replaceAll('Pick files to apply.', 'Tick files to send.').replaceAll('before applying', 'before you send').replaceAll('then apply again', 'then send again');

  Future<void> compare() => _run('Comparing', _compare);

  Future<void> _compare(WorkspaceSync sync) async {
    final List<CatalogEntry> listed = await sync.catalog();
    final PushPlan plan = await sync.comparePush();
    if (!sync.active) return;
    _listed = listed;
    _plan = plan;
    _planFor = sync.serverId;
    _compared = _editor.store.workspace?.documents;
    _note(const <String, List<Diagnostic>>{});
  }

  List<PushEntry> get _sending {
    final Set<String> ticked = this.ticked;
    return <PushEntry>[
      for (final PushEntry each in plan?.entries ?? const <PushEntry>[])
        if (ticked.contains(each.key)) each,
    ];
  }

  Future<bool> _accepted(WorkspaceSync sync, List<PushEntry> files) async {
    final Map<String, List<Diagnostic>> found = await sync.validate(files);
    if (!sync.active) return false;
    _note(found);
    final int errors = errorCount(found);
    if (errors > 0) failure = '$_server found ${countOf(errors, 'problem')} in ${countOf(found.length, 'file')}. Nothing was sent.';
    return errors == 0;
  }

  String get _server => server?.name ?? 'The server';

  /// Lets the server look at what is ticked without writing it.
  Future<void> check() => _run('Checking', (WorkspaceSync sync) async {
        final List<PushEntry> files = _sending;
        result = null;
        if (files.isNotEmpty && await _accepted(sync, files)) result = '$_server accepts ${countOf(files.length, 'file')}';
      });

  Future<void> send() => _run('Checking', (WorkspaceSync sync) async {
        result = null;
        if (outdated) await _compare(sync);
        final List<PushEntry> files = _sending;
        if (files.isEmpty || !await _accepted(sync, files) || !sync.active) return;
        final List<PushEntry> replaced = files.where((PushEntry each) => each.state == SyncState.conflict).toList();
        if (replaced.isNotEmpty) {
          final WorkAnswer answer = await _editor.questions.ask(WorkQuestion(
            'Replace ${countOf(replaced.length, 'file')} on ${closing(_server, '?')}',
            text: '${replaced.take(4).map((PushEntry each) => _local(each).name).join(', ')}${replaced.length > 4 ? ' and ${replaced.length - 4} more' : ''}',
            main: 'Replace and send',
            destructive: true,
          ));
          if (answer != WorkAnswer.main || !sync.active) return;
        }
        _change(() => busy = 'Sending');
        await _settle(sync, await sync.push(files, message: note));
      });

  Future<void> checkPending() => _run('Checking', (WorkspaceSync sync) async {
        final PushResult? answer = await sync.checkPending();
        if (answer != null) await _settle(sync, answer);
      });

  Future<void> _settle(WorkspaceSync sync, PushResult answer) async {
    if (!sync.active) return;
    switch (answer) {
      case PushApplied(:final int count, :final String changeId):
        result = 'Sent ${countOf(count, 'file')} at ${clock(DateTime.now())}${_editor.advanced ? ', change $changeId' : ''}';
        note = '';
        _ticks[DeskSide.send]!.clear();
        await _compare(sync);
      case PushConflicted(:final List<String> keys):
        failure = '${countOf(keys.length, 'file')} changed on $_server meanwhile. Nothing was sent.';
        await _compare(sync);
      case PushRefused(:final Map<String, List<Diagnostic>> diagnostics):
        _note(diagnostics);
        failure = '$_server refused ${countOf(diagnostics.length, 'file')}. Nothing was sent.';
      case PushLost():
        failure = 'The last send did not arrive. Nothing was written.';
        await _compare(sync);
      case PushWaiting():
        failure = '$_server still writes the last send.';
    }
  }

  /// Takes the ticked files of the server into the workspace.
  Future<void> get() => _run('Getting', (WorkspaceSync sync) async {
        result = null;
        if (outdated) await _compare(sync);
        final Set<String> ticked = this.ticked;
        final List<CatalogEntry> files = _listed.where((CatalogEntry each) => ticked.contains(each.key)).toList();
        if (files.isEmpty) return;
        final ({int written, int kept}) got = await sync.pull(files, takeServer: true);
        if (!sync.active) return;
        _editor.toasts.undoable('Got ${countOf(got.written, 'file')} from $_server');
        _ticks[DeskSide.get]!.clear();
        await _compare(sync);
      });
}
