/// Syncing a local workspace with a paired server once one is connected:
/// comparing documents with the server's catalog, validating a push on the
/// server, sending it as one change set, and pulling server documents in.
/// The workspace stays local; nothing is bound to the server. Documents are
/// read with batch reads, retried after the server's rate-limit hint.
library;

import 'dart:convert';

import '../logic/change_sets.dart';
import '../logic/gui/gui_json.dart';
import '../logic/offline/sync_plan.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart';
import '../services/server/connection_status.dart';
import '../services/server/error_copy.dart';
import '../services/server/server_connection.dart';
import '../services/server/server_profiles.dart';
import '../services/server/transport.dart';
import 'catalog_entry.dart';
import 'document_loader.dart';
import 'editor_store.dart';
import 'server_catalog.dart';
import 'workspace_repository.dart';

/// A request that did not get an answer it could use.
class SyncFailure implements Exception {
  const SyncFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The server's answer to a push.
sealed class PushResult {
  const PushResult();
}

class PushApplied extends PushResult {
  const PushApplied(this.changeId, this.count);

  final String changeId;
  final int count;
}

/// The server's copy of some documents moved after the compare; nothing was
/// written.
class PushConflicted extends PushResult {
  const PushConflicted(this.keys);

  final List<String> keys;
}

/// The server's validators refused documents; nothing was written.
class PushRefused extends PushResult {
  const PushRefused(this.diagnostics);

  final Map<String, List<Diagnostic>> diagnostics;
}

/// The server has no record of the push: it never arrived, nothing was
/// written, and it can be sent again.
class PushLost extends PushResult {
  const PushLost();
}

/// The server is still writing the push.
class PushWaiting extends PushResult {
  const PushWaiting();
}

/// A push sent from this browser whose answer has not been read yet. Kept in
/// localStorage, so a reload or a lost answer asks the server
/// (`GET /v1/changes/{key}`) instead of sending it blind a second time.
class PendingPush {
  const PendingPush({required this.serverId, required this.idempotencyKey, required this.documents, required this.sentAt});

  final String serverId;
  final String idempotencyKey;
  final List<String> documents;
  final DateTime sentAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'serverId': serverId,
        'idempotencyKey': idempotencyKey,
        'documents': documents,
        'sentAt': sentAt.toUtc().toIso8601String(),
      };

  static PendingPush? fromJson(Object? json) {
    if (json is! Map<String, Object?> || json['serverId'] is! String || json['idempotencyKey'] is! String || json['documents'] is! List<Object?>) {
      return null;
    }
    return PendingPush(
      serverId: json['serverId']! as String,
      idempotencyKey: json['idempotencyKey']! as String,
      documents: <String>[for (final Object? key in json['documents']! as List<Object?>) '$key'],
      sentAt: DateTime.tryParse('${json['sentAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

class WorkspaceSync {
  WorkspaceSync({
    required this.store,
    required this.workspaceId,
    required this.connection,
    required this.records,
    this.targetIsCurrent,
    String Function()? newKey,
  })  : _workspaceSession = store.workspaceSession,
        _newKey = newKey ?? newIdempotencyKey;

  final EditorStore store;
  final String workspaceId;
  final ServerConnection connection;
  final bool Function()? targetIsCurrent;
  final int _workspaceSession;

  String get serverId => connection.profile.id;

  /// Where unanswered pushes are kept (localStorage in the browser).
  final KeyValueStore records;
  final String Function() _newKey;

  static String recordKey(String workspaceId, [String? serverId]) =>
      serverId == null ? 'animus.push.$workspaceId' : 'animus.push.$workspaceId.$serverId';

  bool get active =>
      store.workspaceSession == _workspaceSession && store.workspace?.id == workspaceId && (targetIsCurrent?.call() ?? true);

  WorkspaceSnapshot _requireWorkspace() {
    if (!active) throw const SyncFailure('The workspace or server changed. Compare again in the current workspace.');
    return store.workspace!;
  }

  Future<ApiResponse> _call(ApiRequest request, String what, {bool retry = false}) async {
    try {
      return await (retry ? connection.requestRetrying(request) : connection.request(request));
    } on NotConnected catch (offline) {
      throw SyncFailure('Could not $what. ${offline.status.message ?? 'The server is not connected. Connect and try again.'}');
    } on TransportFailure catch (failure) {
      throw SyncFailure('Could not $what. ${failure.message}');
    }
  }

  /// This workspace's unanswered push to this server, if any.
  PendingPush? get pending => _pendingRecord?.$2;

  (String, PendingPush)? get _pendingRecord {
    for (final String key in <String>[recordKey(workspaceId, serverId), recordKey(workspaceId)]) {
      final PendingPush? record = _readRecord(key);
      if (record?.serverId == serverId) return (key, record!);
    }
    return null;
  }

  PendingPush? _readRecord(String key) {
    final String? text = records.read(key);
    if (text == null) return null;
    try {
      return PendingPush.fromJson(jsonDecode(text));
    } on FormatException {
      return null;
    }
  }

  void _clear(String key, PendingPush record) {
    final PendingPush? current = _readRecord(key);
    if (current?.serverId == record.serverId && current?.idempotencyKey == record.idempotencyKey) records.remove(key);
  }

  /// Every document the server lists, every page.
  Future<List<CatalogEntry>> catalog() async {
    final (List<CatalogEntry>? entries, ErrorCopy? problem) =
        await ServerCatalog.fetchAll((ApiRequest request) => _call(request, 'load the server catalog', retry: true));
    if (entries == null) throw SyncFailure('Could not load the server catalog. ${problem?.text ?? ''}'.trim());
    return entries;
  }

  /// The server's copies of [keys] (missing ones are left out), read in
  /// batches a few at a time.
  Future<Map<String, ServerBase>> fetch(Iterable<String> keys) async {
    final Map<String, ServerBase> copies = <String, ServerBase>{};
    final DocumentLoader loader = DocumentLoader(
      send: connection.requestRetrying,
      deliver: (List<FetchedDocument> documents) async {
        for (final FetchedDocument document in documents) {
          copies[document.key] = document.base;
        }
      },
      quiet: () => false,
    );
    final LoadResult result = await loader.load(<String>[for (final String key in keys) if (parseDocumentKey(key) != null) key]);
    if (!result.complete) {
      throw SyncFailure('Could not read ${result.failed.length} of the files from the server. ${result.reason?.text ?? ''}'.trim());
    }
    return copies;
  }

  /// Compares every document of the open workspace with the server.
  Future<PushPlan> comparePush() async {
    final WorkspaceSnapshot workspace = _requireWorkspace();
    final Set<String> listed = <String>{for (final CatalogEntry entry in await catalog()) entry.key};
    final Iterable<String> shared = <String>[
      for (final AnimusDocument document in workspace.documents)
        if (listed.contains(documentKey(document.kind, document.id))) documentKey(document.kind, document.id),
    ];
    final Map<String, ServerBase> copies = await fetch(shared);
    if (!identical(workspace, _requireWorkspace())) throw const SyncFailure('The workspace changed during the compare. Compare again.');
    return planPush(workspace.documents, copies);
  }

  /// The server's validators on [selection]; diagnostics by key, empty when
  /// it accepts all of them.
  Future<Map<String, List<Diagnostic>>> validate(List<PushEntry> selection) async {
    if (selection.isEmpty) return const <String, List<Diagnostic>>{};
    final ApiResponse response = await _call(ApiRequest('POST', '/v1/validate', body: <String, Object?>{'documents': pushChanges(selection)}), 'validate');
    final Object? body = response.body;
    if (!response.ok || body is! Map<String, Object?>) throw SyncFailure('Could not validate. ${response.problem.text}');
    return <String, List<Diagnostic>>{
      for (final Object? raw in asList(body['documents']))
        if (diagnosticsOf(asMap(raw)['diagnostics']).isNotEmpty) '${asMap(raw)['kind']}:${asMap(raw)['id']}': diagnosticsOf(asMap(raw)['diagnostics']),
    };
  }

  /// Sends [selection] as one change set. The push is recorded first, and
  /// the record is kept when the answer does not arrive, so [checkPending]
  /// asks the server what happened rather than a blind second send that
  /// would read as a conflict. When it applies, the local documents take the
  /// revision the server stored, so the next compare finds them the same.
  Future<PushResult> push(List<PushEntry> selection, {String? message}) async {
    if (selection.isEmpty) throw const SyncFailure('Nothing selected. Tick files to send.');
    await store.settled();
    final WorkspaceSnapshot workspace = _requireWorkspace();
    if (selection.any((PushEntry entry) => workspace.byKey[entry.key]?.source != entry.document.source)) {
      throw const SyncFailure('The selected files changed. Compare again before applying.');
    }
    if (pending != null) {
      throw const SyncFailure('An earlier push has no answer yet. Press Check the earlier push.');
    }
    final PendingPush record = PendingPush(
      serverId: serverId,
      idempotencyKey: _newKey(),
      documents: <String>[for (final PushEntry entry in selection) entry.key],
      sentAt: DateTime.now().toUtc(),
    );
    final String key = recordKey(workspaceId, serverId);
    if (!records.write(key, jsonEncode(record.toJson()))) {
      _clear(key, record);
      throw const SyncFailure('Nothing was sent: the browser refused to store the push record. '
          'Leave private browsing or free site storage, then push again.');
    }
    final ApiResponse response;
    try {
      response = await connection.request(ApiRequest('POST', '/v1/changes', body: <String, Object?>{
        'idempotencyKey': record.idempotencyKey,
        'documents': pushChanges(selection),
        if (message != null && message.trim().isNotEmpty) 'message': message.trim(),
      }));
    } on NotConnected catch (offline) {
      _clear(key, record);
      throw SyncFailure('Nothing was sent. ${offline.status.message ?? 'The server is not connected. Connect and try again.'}');
    } on TransportFailure catch (failure) {
      throw SyncFailure('The push went out but its answer did not arrive (${failure.copy.cause.toLowerCase().replaceAll(RegExp(r'\.$'), '')}). '
          'Press Check the earlier push once connected.');
    }
    final ChangeOutcome? outcome = ChangeOutcome.parse(response.body);
    if (outcome == null && (response.status >= 500 || response.errorCode == 'busy' || response.errorCode == 'rate-limited')) {
      throw SyncFailure('${response.problem.cause} Press Check the earlier push soon.');
    }
    _clear(key, record);
    return switch (outcome) {
      final ChangeApplied applied => await _applied(applied, selection: selection),
      final ChangeConflicted conflicted => PushConflicted(<String>[for (final ServerConflict conflict in conflicted.conflicts) conflict.key]),
      final ChangeInvalid invalid => PushRefused(invalid.diagnostics),
      null => throw SyncFailure('The server refused the push. ${response.problem.text}'),
    };
  }

  /// Asks the server about the unanswered push and settles it.
  Future<PushResult?> checkPending() async {
    _requireWorkspace();
    final (String, PendingPush)? pendingRecord = _pendingRecord;
    if (pendingRecord == null) return null;
    final (String key, PendingPush record) = pendingRecord;
    final ApiResponse response = await _call(ApiRequest('GET', '/v1/changes/${Uri.encodeComponent(record.idempotencyKey)}'), 'check the earlier push');
    final Object? body = response.body;
    if (!response.ok || body is! Map<String, Object?>) {
      throw SyncFailure('Could not check the earlier push. ${response.problem.text}');
    }
    switch (body['status']) {
      case 'unknown':
        _clear(key, record);
        return const PushLost();
      case 'applied' || 'conflict' || 'invalid':
        _clear(key, record);
        return switch (ChangeOutcome.parse(body['result'])) {
          final ChangeApplied applied => await _applied(applied),
          final ChangeConflicted conflicted => PushConflicted(<String>[for (final ServerConflict conflict in conflicted.conflicts) conflict.key]),
          final ChangeInvalid invalid => PushRefused(invalid.diagnostics),
          null => const PushLost(),
        };
      default:
        return const PushWaiting();
    }
  }

  /// Gives the pushed local documents the stored revision. With [selection]
  /// the sent sources are known; after a reload they are matched against the
  /// server's copies instead, so an edit made since is never overwritten.
  Future<PushApplied> _applied(ChangeApplied applied, {List<PushEntry>? selection}) async {
    final PushApplied result = PushApplied(applied.changeId, applied.documents.length);
    if (!active) return result;
    final Map<String, ServerBase>? copies =
        selection == null ? await fetch(<String>[for (final AppliedDocument document in applied.documents) document.key]) : null;
    if (!active) return result;
    final WorkspaceSnapshot workspace = store.workspace!;
    final List<DocumentChange> changes = <DocumentChange>[];
    if (selection != null) {
      final Map<String, Object?> stored = pushedSources(selection, applied);
      for (final PushEntry entry in selection) {
        if (stored.containsKey(entry.key) && workspace.byKey[entry.key]?.source == entry.document.source) {
          changes.add(DocumentChange(entry.document.kind, entry.document.id, prettyJson(stored[entry.key])));
        }
      }
    } else {
      for (final AppliedDocument document in applied.documents) {
        final AnimusDocument? local = workspace.byKey[document.key];
        final ServerBase? copy = copies![document.key];
        if (local == null || copy == null) continue;
        final Object? revised = withServerRevision(document.kind, local.json, document.revision);
        if (jsonEquals(revised, copy.source) && !jsonEquals(revised, local.json)) {
          changes.add(DocumentChange(document.kind, document.id, prettyJson(revised)));
        }
      }
    }
    if (changes.isNotEmpty) {
      await store.commitIfCurrent(workspace, documents: changes, targetIsCurrent: () => active, undoable: false);
    }
    return result;
  }

  /// Pulls the chosen server copies into the initiating workspace as one undo step.
  Future<({int written, int kept})> pull(List<CatalogEntry> entries, {required bool takeServer}) async {
    final WorkspaceSnapshot workspace = _requireWorkspace();
    final Map<String, ServerBase> copies = await fetch(<String>[for (final CatalogEntry entry in entries) entry.key]);
    if (!identical(workspace, _requireWorkspace())) throw const SyncFailure('The workspace changed while reading the server. Pull again.');
    final PullPlan plan = planPull(copies, workspace.documents);
    final List<PullEntry> conflicts = plan.where(SyncState.conflict);
    final Map<String, PullChoice> choices = <String, PullChoice>{if (takeServer) for (final PullEntry entry in conflicts) entry.key: PullChoice.take};
    final List<({DocumentKind kind, String id, String source, String path})> writes = pullWrites(plan, choices);
    if (writes.isNotEmpty) {
      final bool committed = await store.commitIfCurrent(
        workspace,
        documents: <DocumentChange>[
          for (final ({DocumentKind kind, String id, String source, String path}) write in writes)
            DocumentChange(write.kind, write.id, write.source, path: write.path),
        ],
        targetIsCurrent: () => active,
      );
      if (!committed) throw const SyncFailure('The workspace or server changed during the pull. Check the workspace before pulling again.');
    }
    return (written: writes.length, kept: takeServer ? 0 : conflicts.length);
  }
}
