import 'dart:async';
import 'dart:convert';

import 'package:animus_editor/logic/change_sets.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/json_merge.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/model/document_summary.dart';
import 'package:animus_editor/model/server_binding.dart';
import 'package:animus_editor/services/server/server_connection.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:animus_editor/state/catalog_entry.dart';
import 'package:animus_editor/state/document_loader.dart';
import 'package:animus_editor/state/library.dart';
import 'package:animus_editor/state/live_session.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import 'support/edit_source.dart';
import 'support/fake_transport.dart';

/// A tiny editor-v1 server over [FakeNetwork]: stored documents with
/// revisions and hashes, all-or-nothing applies, idempotency and undo.
class MiniServer {
  final Map<String, Map<String, Object?>> documents = <String, Map<String, Object?>>{};
  final Map<String, Map<String, Object?>> results = <String, Map<String, Object?>>{};
  final Map<String, Map<String, Map<String, Object?>?>> receipts = <String, Map<String, Map<String, Object?>?>>{};
  int applied = 0;
  String? previewId;

  /// Runs before each request is answered.
  void Function(ApiRequest request)? before;

  void put(DocumentKind kind, String id, Map<String, Object?> source, {int? revision}) {
    final String key = documentKey(kind, id);
    final int next = revision ?? (((documents[key]?['revision'] as int?) ?? 0) + 1);
    final Map<String, Object?> stored = <String, Object?>{...source, if (revisionedKinds.contains(kind)) 'revision': next};
    documents[key] = <String, Object?>{
      'kind': kind.wireName,
      'id': id,
      'path': '${kind.folder}/$id.json',
      'revision': next,
      'hash': 'sha256:${sha256.convert(utf8.encode(jsonEncode(stored)))}',
      'source': stored,
    };
  }

  Map<String, Object?> version(Map<String, Object?> document) => <String, Object?>{
        for (final String field in <String>['kind', 'id', 'path', 'revision', 'hash']) field: document[field],
        'summary': summarizeDocument(DocumentKind.parse(document['kind']! as String)!, document['id']! as String, document['source']).fields,
      };

  int batchReads = 0;

  /// Catalog entries per page; the cursor is the index of the next entry.
  int pageSize = 1000;

  /// The next [rateLimited] batch reads answer 429 with a retry hint.
  int rateLimited = 0;

  /// Refs in each batch read, in order.
  final List<int> readSizes = <int>[];

  /// Documents the batch read refuses with this error code instead of reading.
  final Map<String, String> refused = <String, String>{};

  /// What `GET /v1/admin/position` answers; null answers 404, as a server
  /// from before the endpoint does.
  Map<String, Object?>? adminPosition = <String, Object?>{'online': false};

  ApiResponse handle(ApiRequest request) {
    before?.call(request);
    final Uri uri = Uri.parse(request.path);
    final List<String> segments = uri.pathSegments;
    if (request.method == 'GET' && uri.path == '/v1/catalog') {
      final List<Map<String, Object?>> all = documents.values.toList();
      final int from = int.tryParse(uri.queryParameters['after'] ?? '') ?? 0;
      final int to = from + pageSize < all.length ? from + pageSize : all.length;
      return ApiResponse(200, <String, Object?>{
        'documents': <Object?>[for (final Map<String, Object?> document in all.sublist(from, to)) version(document)],
        'next': to < all.length ? '$to' : null,
      });
    }
    if (request.method == 'POST' && uri.path == '/v1/documents/read') {
      if (rateLimited > 0) {
        rateLimited--;
        return const ApiResponse(429, <String, Object?>{'error': <String, Object?>{'code': 'rate-limited', 'message': 'slow', 'retryAfterMillis': 50}});
      }
      batchReads++;
      readSizes.add(((request.body! as Map<String, Object?>)['refs']! as List<Object?>).length);
      final List<Map<String, Object?>> refs = <Map<String, Object?>>[
        for (final Object? ref in (request.body! as Map<String, Object?>)['refs']! as List<Object?>) ref! as Map<String, Object?>,
      ];
      return ApiResponse(200, <String, Object?>{
        'documents': <Object?>[
          for (final Map<String, Object?> ref in refs)
            if (!refused.containsKey('${ref['kind']}:${ref['id']}'))
              if (documents['${ref['kind']}:${ref['id']}'] case final Map<String, Object?> document) <String, Object?>{...document, 'summary': version(document)['summary']},
        ],
        'errors': <Object?>[
          for (final Map<String, Object?> ref in refs)
            if (refused['${ref['kind']}:${ref['id']}'] case final String code)
              <String, Object?>{'kind': ref['kind'], 'id': ref['id'], 'code': code, 'message': code}
            else if (!documents.containsKey('${ref['kind']}:${ref['id']}'))
              <String, Object?>{'kind': ref['kind'], 'id': ref['id'], 'code': 'not-found', 'message': 'none'},
        ],
        'remaining': <Object?>[],
      });
    }
    if (request.method == 'GET' && segments.length >= 4 && segments[1] == 'documents') {
      final Map<String, Object?>? document = documents['${segments[2]}:${segments.sublist(3).join('/')}'];
      return document == null
          ? const ApiResponse(404, <String, Object?>{'error': <String, Object?>{'code': 'not-found', 'message': 'none'}})
          : ApiResponse(200, document);
    }
    if (request.method == 'POST' && segments.length == 4 && segments[1] == 'npcs' && (segments[3] == 'spawn' || segments[3] == 'despawn')) {
      // As the Java server: the NPC file gets `spawned` and a new revision; the catalog event follows.
      final String id = Uri.decodeComponent(segments[2]);
      final Map<String, Object?> source = documents['npc:$id']!['source']! as Map<String, Object?>;
      put(DocumentKind.npc, id, <String, Object?>{...source, 'spawned': segments[3] == 'spawn'});
      return ApiResponse(200, <String, Object?>{'id': id, 'spawned': segments[3] == 'spawn'});
    }
    if (request.method == 'GET' && uri.path == '/v1/admin/position') {
      final Map<String, Object?>? position = adminPosition;
      return position == null ? const ApiResponse(404, <String, Object?>{'error': <String, Object?>{'code': 'not-found', 'message': 'No endpoint'}}) : ApiResponse(200, position);
    }
    if (request.method == 'POST' && uri.path == '/v1/validate') {
      final List<Object?> changes = (request.body! as Map<String, Object?>)['documents']! as List<Object?>;
      final List<Object?> results = <Object?>[];
      bool valid = true;
      for (final Object? raw in changes) {
        final Map<String, Object?> change = raw! as Map<String, Object?>;
        final Object? name = (change['source'] as Map<String, Object?>?)?['name'];
        final bool bad = name is String && name.length > 16;
        valid &= !bad;
        results.add(<String, Object?>{
          'kind': change['kind'],
          'id': change['id'],
          'diagnostics': <Object?>[if (bad) <String, Object?>{'severity': 'error', 'path': r'$.name', 'message': 'name is longer than 16'}],
        });
      }
      return ApiResponse(200, <String, Object?>{'valid': valid, 'documents': results});
    }
    if (request.method == 'POST' && uri.path == '/v1/previews') {
      previewId = 'prev_000000000001';
      return ApiResponse(200, <String, Object?>{
        'previewId': previewId,
        'viewer': '00000000-0000-0000-0000-000000000001',
        'expiresAt': '2026-11-04T12:15:00Z',
        'npcs': <Object?>[
          for (final Object? raw in (request.body! as Map<String, Object?>)['documents']! as List<Object?>)
            if ((raw! as Map<String, Object?>)['kind'] == 'npc') (raw as Map<String, Object?>)['id'],
        ],
        'hidden': <Object?>[
          for (final Object? raw in (request.body! as Map<String, Object?>)['documents']! as List<Object?>)
            if ((raw! as Map<String, Object?>)['kind'] == 'npc') (raw as Map<String, Object?>)['id'],
        ],
      });
    }
    if (request.method == 'POST' && uri.path == '/v1/changes') return _apply(request.body! as Map<String, Object?>);
    if (request.method == 'GET' && segments.length == 3 && segments[1] == 'changes') {
      final Map<String, Object?>? result = results[segments[2]];
      return ApiResponse(200, <String, Object?>{'idempotencyKey': segments[2], 'status': result == null ? 'unknown' : result['status'], 'result': ?result});
    }
    if (request.method == 'POST' && segments.length == 4 && segments[3] == 'undo') {
      final String key = (request.body! as Map<String, Object?>)['idempotencyKey']! as String;
      final Map<String, Map<String, Object?>?> receipt = receipts[segments[2]]!;
      final List<Object?> written = <Object?>[];
      receipt.forEach((String documentKey, Map<String, Object?>? previous) {
        final (DocumentKind, String) parsed = parseDocumentKey(documentKey)!;
        if (previous == null) {
          documents.remove(documentKey);
          written.add(<String, Object?>{'kind': parsed.$1.wireName, 'id': parsed.$2, 'revision': 0, 'hash': null});
        } else {
          put(parsed.$1, parsed.$2, Map<String, Object?>.of(previous['source']! as Map<String, Object?>)..remove('revision'));
          written.add(<String, Object?>{'kind': parsed.$1.wireName, 'id': parsed.$2, 'revision': documents[documentKey]!['revision'], 'hash': documents[documentKey]!['hash']});
        }
      });
      final Map<String, Object?> result = <String, Object?>{'status': 'applied', 'changeId': 'chg_${(++applied).toString().padLeft(8, '0')}', 'idempotencyKey': key, 'documents': written};
      results[key] = result;
      return ApiResponse(200, result);
    }
    return const ApiResponse(404, <String, Object?>{'error': <String, Object?>{'code': 'not-found', 'message': 'no'}});
  }

  ApiResponse _apply(Map<String, Object?> body) {
    final String key = body['idempotencyKey']! as String;
    if (results.containsKey(key)) return ApiResponse(results[key]!['status'] == 'applied' ? 200 : 409, results[key]);
    final List<Map<String, Object?>> changes = <Map<String, Object?>>[for (final Object? raw in body['documents']! as List<Object?>) raw! as Map<String, Object?>];
    final List<Object?> conflicts = <Object?>[];
    for (final Map<String, Object?> change in changes) {
      final Object? from = change['from'];
      final String baseKey = '${change['kind']}:${from is Map<String, Object?> ? from['id'] : change['id']}';
      final Map<String, Object?>? current = documents[baseKey];
      if (current?['hash'] != change['baseHash'] || (from != null && documents.containsKey('${change['kind']}:${change['id']}'))) {
        conflicts.add(<String, Object?>{
          'kind': change['kind'],
          'id': change['id'],
          'baseRevision': change['baseRevision'],
          'baseHash': change['baseHash'],
          'current': current == null ? null : <String, Object?>{'revision': current['revision'], 'hash': current['hash'], 'source': current['source']},
        });
      }
    }
    if (conflicts.isNotEmpty) {
      final Map<String, Object?> result = <String, Object?>{'status': 'conflict', 'idempotencyKey': key, 'conflicts': conflicts};
      results[key] = result;
      return ApiResponse(409, result);
    }
    final String changeId = 'chg_${(++applied).toString().padLeft(8, '0')}';
    final Map<String, Map<String, Object?>?> receipt = <String, Map<String, Object?>?>{};
    final List<Object?> written = <Object?>[];
    for (final Map<String, Object?> change in changes) {
      final DocumentKind kind = DocumentKind.parse(change['kind']! as String)!;
      final String id = change['id']! as String;
      final String documentKey = '${kind.wireName}:$id';
      receipt[documentKey] = documents[documentKey];
      final Object? from = change['from'];
      if (from is Map<String, Object?>) {
        final String oldKey = '${kind.wireName}:${from['id']}';
        receipt[oldKey] = documents[oldKey];
        final int revision = documents.remove(oldKey)!['revision']! as int;
        put(kind, id, Map<String, Object?>.of(change['source']! as Map<String, Object?>)..remove('revision'), revision: revision + 1);
        written.add(<String, Object?>{'kind': kind.wireName, 'id': id, 'revision': revision + 1, 'hash': documents[documentKey]!['hash'], 'from': <String, Object?>{'id': from['id']}});
      } else if (change['delete'] == true) {
        final int revision = documents.remove(documentKey)!['revision']! as int;
        written.add(<String, Object?>{'kind': kind.wireName, 'id': id, 'revision': revision, 'hash': null});
      } else {
        put(kind, id, Map<String, Object?>.of(change['source']! as Map<String, Object?>)..remove('revision'));
        written.add(<String, Object?>{'kind': kind.wireName, 'id': id, 'revision': documents[documentKey]!['revision'], 'hash': documents[documentKey]!['hash']});
      }
    }
    receipts[changeId] = receipt;
    final Map<String, Object?> result = <String, Object?>{'status': 'applied', 'changeId': changeId, 'idempotencyKey': key, 'documents': written};
    results[key] = result;
    return ApiResponse(200, result);
  }
}

/// A repository whose saves wait while [hold] is set, to keep an edit queued.
class HeldRepository extends MemoryWorkspaceRepository {
  Completer<void>? hold;

  @override
  Future<void> save(WorkspaceSnapshot snapshot, {WorkspaceSnapshot? previous, Set<String>? changed}) async {
    await hold?.future;
    await super.save(snapshot, previous: previous, changed: changed);
  }
}

void main() {
  late MiniServer server;
  late HeldRepository repository;
  late FakeNetwork network;
  late ServerConnection connection;
  late EditorStore store;
  late LiveSession session;
  int keys = 0;

  setUp(() async {
    server = MiniServer()
      ..put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Guard', 'spawned': true})
      ..put(DocumentKind.npc, 'town/baker', <String, Object?>{'schemaVersion': 1, 'id': 'baker', 'group': 'town', 'name': 'Baker'});
    network = FakeNetwork(serverHandler(rest: (ApiRequest request) => server.handle(request)));
    // The pause after a loss is over at once; every longer wait is held.
    final Waits waits = Waits();
    connection = ServerConnection(profile: profile, token: token, open: network.open, delay: (Duration time) => time < returnPause.$2 ? Future<void>.value() : waits(time));
    repository = HeldRepository();
    store = EditorStore(repository: repository, schemas: SharedSchemas.embedded, newId: () => 'ws-1');
    await store.openServerWorkspace('server-${profile.id}', 'Town', ServerBinding(serverId: profile.id, fingerprint: profile.fingerprint));
    session = LiveSession(store: store, connection: connection, serverId: profile.id, newKey: () => 'key-${(keys++).toString().padLeft(20, '0')}');
    session.start();
    await connection.connect();
    await settle();
  });

  tearDown(() async {
    await session.dispose();
    await connection.dispose();
  });

  Future<void> openAll() => session.ensureLoaded(<DocumentRef>[for (final CatalogEntry entry in session.catalog) DocumentRef(entry.kind, entry.id)]);

  Future<void> edit(String id, Map<String, Object?> Function(Map<String, Object?> json) change) async {
    final AnimusDocument document = store.document(DocumentKind.npc, id)!;
    await store.editSource(DocumentKind.npc, id, prettyJson(change(Map<String, Object?>.of(document.json! as Map<String, Object?>))));
  }

  test('should list the catalog with names once online and read every document in the background', () async {
    expect(session.catalog.map((CatalogEntry entry) => entry.id), <String>['town/baker', 'town/guard']);
    expect(store.library(DocumentKind.npc).map((LibraryEntry entry) => entry.name), <String>['Baker', 'Guard']);
    expect(store.workspace!.documents.length, 2);
    expect(server.batchReads, 1, reason: 'one batch read, no read per document');
    expect(network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path.startsWith('/v1/documents/npc')), isEmpty);
    expect(store.workspace!.server!.bases['npc:town/guard']!.revision, 1);
    expect(session.stateOf(DocumentKind.npc, 'town/guard'), DraftState.clean);
    expect(store.document(DocumentKind.npc, 'town/guard')!.path, 'npcs/town/guard.json');
  });

  test('should read where the paired player stands, and nothing when they are offline or the server cannot say', () async {
    server.adminPosition = <String, Object?>{'online': true, 'world': 'world_nether', 'x': 12.5, 'y': 70, 'z': -3.5, 'yaw': 90, 'pitch': 10};
    expect(await session.adminSpot(), (world: 'world_nether', x: 12.5, y: 70.0, z: -3.5, yaw: 90.0));
    server.adminPosition = <String, Object?>{'online': false};
    expect(await session.adminSpot(), isNull);
    server.adminPosition = null;
    expect(await session.adminSpot(), isNull, reason: 'an older server has no such endpoint');
  });

  test('should read a document it is asked for once, quietly, with its server base', () async {
    final String hash = 'ab' * 32;
    final Map<String, Object?> skin = <String, Object?>{'signature': 'sig', 'skinName': 'x' * 36, 'textureRaw': 'e30='};
    server.put(DocumentKind.skin, hash, skin);
    final List<LiveNotice> notices = <LiveNotice>[];
    session.notices.listen(notices.add);
    final int before = network.sent.length;
    final List<LoadResult> results = await Future.wait(<Future<LoadResult>>[
      session.ensureLoaded(<DocumentRef>[DocumentRef(DocumentKind.skin, hash)]),
      session.ensureLoaded(<DocumentRef>[DocumentRef(DocumentKind.skin, hash)]),
    ]);
    expect(results.first.loaded, <String>['skin:$hash']);
    await session.ensureLoaded(<DocumentRef>[DocumentRef(DocumentKind.skin, hash)]);
    expect(store.document(DocumentKind.skin, hash)!.json, skin);
    expect(store.workspace!.server!.bases['skin:$hash'], isNotNull);
    expect(network.sent.length - before, 1, reason: 'one batch read for the skin');
    expect(notices, isEmpty);
    final LoadResult missing = await session.ensureLoaded(<DocumentRef>[DocumentRef(DocumentKind.skin, 'cd' * 32)]);
    expect(missing.missing, <String>['skin:${'cd' * 32}']);
    expect(store.document(DocumentKind.skin, 'cd' * 32), isNull, reason: 'the server has no such skin');
  });

  test('should apply a change set and move the base to the new revision', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    expect(session.drafts.single.state, DraftState.modified);
    await session.apply(message: 'rename');
    expect(server.documents['npc:town/guard']!['revision'], 2);
    expect((server.documents['npc:town/guard']!['source']! as Map<String, Object?>)['name'], 'Captain');
    expect(store.workspace!.server!.bases['npc:town/guard']!.revision, 2);
    expect(store.workspace!.server!.bases['npc:town/guard']!.hash, server.documents['npc:town/guard']!['hash']);
    expect(session.drafts, isEmpty);
    expect(store.workspace!.server!.history.single.changeId, 'chg_00000001');
    expect(store.workspace!.server!.pending, isEmpty);
  });

  test('should keep an edit made while an apply is in flight and send edits queued before it', () async {
    await openAll();
    final AnimusDocument shown = store.document(DocumentKind.npc, 'town/guard')!;
    // Two quick edits from the same shown document, then Apply at once.
    unawaited(store.commit(documents: <DocumentChange>[DocumentChange.update(DocumentKind.npc, shown.id, writeAt(shown.json, <JsonStep>['name'], 'Captain'))]));
    unawaited(store.commit(documents: <DocumentChange>[DocumentChange.update(DocumentKind.npc, shown.id, writeAt(shown.json, <JsonStep>['spawned'], false))]));
    final Completer<void> answer = Completer<void>();
    network.gate = (ConnectionPath path, ApiRequest request) async {
      if (request.path == '/v1/changes') await answer.future;
    };
    final Future<bool> applying = session.apply();
    await settle();
    expect(network.sent.where(((ConnectionPath, ApiRequest) entry) => entry.$2.path == '/v1/changes'), hasLength(1));
    // An edit made now waits in the store while the answer arrives.
    repository.hold = Completer<void>();
    final AnimusDocument during = store.document(DocumentKind.npc, shown.id)!;
    final Future<void> late = store.commit(documents: <DocumentChange>[DocumentChange.update(DocumentKind.npc, shown.id, writeAt(during.json, <JsonStep>['type'], 'minecraft:villager'))]);
    answer.complete();
    await settle();
    repository.hold!.complete();
    repository.hold = null;
    expect(await applying, isTrue);
    await late;
    final Map<String, Object?> stored = server.documents['npc:town/guard']!['source']! as Map<String, Object?>;
    expect(stored['name'], 'Captain');
    expect(stored['spawned'], isFalse);
    final Map<String, Object?> draft = store.document(DocumentKind.npc, shown.id)!.json! as Map<String, Object?>;
    expect(draft['type'], 'minecraft:villager', reason: 'the edit made during the apply is kept');
    expect(draft['spawned'], isFalse);
    expect(draft['name'], 'Captain');
    expect(draft['revision'], 2);
    expect(session.drafts.single.state, DraftState.modified);
  });

  test('should show server diagnostics from validation per document', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'A very long name indeed');
    expect(await session.validate(), isFalse);
    expect(session.serverDiagnostics['npc:town/guard']!.single.path, r'$.name');
  });

  test('should drop a server diagnostic once its path is edited and keep the others', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'A very long name indeed');
    expect(await session.validate(), isFalse);
    session.serverDiagnostics['npc:town/guard'] = <Diagnostic>[
      ...session.serverDiagnostics['npc:town/guard']!,
      const Diagnostic(DiagnosticSeverity.error, r'$.type', 'type is not loaded'),
    ];
    await edit('town/guard', (Map<String, Object?> json) => json..['spawned'] = false);
    expect(session.serverDiagnostics['npc:town/guard']!.map((Diagnostic d) => d.path), <String>[r'$.name', r'$.type'], reason: 'an edit elsewhere keeps them');
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Short');
    expect(session.serverDiagnostics['npc:town/guard']!.map((Diagnostic d) => d.path), <String>[r'$.type'], reason: 'the edited path is no longer the one the server saw');
  });

  test('should start a preview with the focused NPC even when unchanged', () async {
    await openAll();
    await session.startPreview(focus: <String>{'npc:town/baker'});
    expect(session.preview!.running, isTrue);
    expect(session.preview!.npcs, <String>['town/baker']);
    network.lastStream.emit(<String, Object?>{'type': 'preview', 'previewId': server.previewId, 'state': 'player-left'});
    await settle();
    expect(session.preview!.state, 'player-left');
  });

  test('should report the live NPCs a running preview hides and clear them when it ends', () async {
    await openAll();
    await session.startPreview(focus: <String>{'npc:town/baker'});
    expect(session.preview!.hidden, <String>['town/baker']);
    await session.endPreview();
    expect(session.preview!.running, isFalse);
  });

  test('should stop on a conflict, merge non-overlapping fields and apply on the server revision', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Guard', 'spawned': false});
    await session.apply();
    expect(server.documents['npc:town/guard']!['revision'], 2, reason: 'nothing written');
    final ConflictView view = session.conflicts['npc:town/guard']!;
    expect(view.server!.revision, 2);
    expect(view.merge.clean, isTrue);
    await session.resolve('npc:town/guard');
    final Map<String, Object?> draft = store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>;
    expect(draft['name'], 'Captain');
    expect(draft['spawned'], isFalse);
    expect(store.workspace!.server!.bases['npc:town/guard']!.revision, 2);
    await session.apply();
    expect(server.documents['npc:town/guard']!['revision'], 3);
    expect(session.conflicts, isEmpty);
  });

  test('should let the user pick a side for a field both changed', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Mine');
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Theirs', 'spawned': true});
    await session.apply();
    expect(session.conflicts['npc:town/guard']!.merge.conflicts.single.path, r'$.name');
    session.choose('npc:town/guard', r'$.name', MergeSide.server);
    await session.resolve('npc:town/guard');
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['name'], 'Theirs');
    expect(session.drafts, isEmpty, reason: 'taking the server side leaves nothing to apply');
  });

  test('should learn after a dropped connection that the change set applied', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    network.dropAfter = (ApiRequest request) => request.path == '/v1/changes';
    await session.apply();
    expect(store.workspace!.server!.pending, isNotEmpty);
    await settle();
    expect(connection.status.path, ConnectionPath.relay);
    await settle();
    expect(store.workspace!.server!.pending, isEmpty);
    expect(store.workspace!.server!.bases['npc:town/guard']!.revision, 2);
    expect(session.drafts, isEmpty);
    expect(session.log.map((LiveNotice notice) => notice.message), contains(startsWith('Applied 1 file')));
  });

  test('should settle a change set still being written at reconnect from its change event', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    ApiRequest? held;
    network.handler = serverHandler(rest: (ApiRequest request) {
      if (request.method == 'POST' && request.path == '/v1/changes' && held == null) {
        // Queued on the server's file lane; the answer is lost with the connection.
        held = request;
        return const ApiResponse(503, <String, Object?>{'error': <String, Object?>{'code': 'busy', 'message': 'lost'}});
      }
      if (request.path.startsWith('/v1/changes/') && server.results.isEmpty) {
        return ApiResponse(200, <String, Object?>{'idempotencyKey': request.path.split('/').last, 'status': 'pending'});
      }
      return server.handle(request);
    });
    network.dropAfter = (ApiRequest request) => request.path == '/v1/changes';
    await session.apply();
    await settle();
    expect(connection.status.online, isTrue);
    expect(session.log.map((LiveNotice notice) => notice.message), contains(contains('still being written')));
    expect(store.workspace!.server!.pending, isNotEmpty);
    final ApiResponse finished = server.handle(held!);
    network.lastStream.emit(<String, Object?>{'type': 'change', 'result': finished.body});
    await settle();
    expect(store.workspace!.server!.pending, isEmpty);
    expect(store.workspace!.server!.bases['npc:town/guard']!.revision, 2);
    expect(session.drafts, isEmpty);
    expect(server.applied, 1, reason: 'the change set was never sent twice');
  });

  test('should explain an event stream closed at its limit, reconnect and refetch what changed meanwhile', () async {
    await openAll();
    final int catalogLoads = network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path == '/v1/catalog').length;
    final int reads = server.batchReads;
    // Events the editor never read: the server dropped them with the stream.
    server.put(DocumentKind.npc, 'town/baker', <String, Object?>{'schemaVersion': 1, 'id': 'baker', 'group': 'town', 'name': 'Night Baker'});
    final FakeSubscription stream = network.lastStream;
    stream.emit(<String, Object?>{'type': 'closing', 'reason': 'limit'});
    await stream.end('limit');
    await settle();
    final List<String> messages = <String>[for (final LiveNotice notice in session.log) notice.message];
    expect(messages.where((String message) => message.contains('Fell behind on server events.')), hasLength(1), reason: 'one notice per close');
    expect(connection.status.online, isTrue);
    expect(network.streams.length, greaterThan(1), reason: 'a new event stream is open');
    expect(network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path == '/v1/catalog').length, greaterThan(catalogLoads));
    expect((store.document(DocumentKind.npc, 'town/baker')!.json! as Map<String, Object?>)['name'], 'Night Baker');
    expect(session.stateOf(DocumentKind.npc, 'town/baker'), DraftState.clean);
    expect(server.batchReads, reads + 1, reason: 'only the changed document is read again, in one batch');
  });

  test('should explain a limit close when the session started after the connection was already online', () async {
    await session.dispose();
    expect(connection.status.online, isTrue, reason: 'pairing connects before the workspace opens its session');
    session = LiveSession(store: store, connection: connection, serverId: profile.id);
    session.start();
    await settle();
    final FakeSubscription stream = network.lastStream;
    stream.emit(<String, Object?>{'type': 'closing', 'reason': 'limit'});
    await stream.end('limit');
    await settle();
    final List<String> messages = <String>[for (final LiveNotice notice in session.log) notice.message];
    expect(messages.where((String message) => message.contains('Fell behind on server events.')), hasLength(1));
    expect(connection.status.online, isTrue);
  });

  test('should show a resync after a reconnect and say plainly what it found', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    // Changed on the server while this editor was cut off: one clean copy, one draft.
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sergeant', 'spawned': true});
    server.put(DocumentKind.npc, 'town/baker', <String, Object?>{'schemaVersion': 1, 'id': 'baker', 'group': 'town', 'name': 'Night Baker'});
    final List<String?> busy = <String?>[];
    session.addListener(() => busy.add(session.busy));
    final FakeSubscription stream = network.lastStream;
    stream.emit(<String, Object?>{'type': 'closing', 'reason': 'limit'});
    await stream.end('limit');
    await settle();
    expect(busy, contains('Resyncing'), reason: 'the live bar shows the resync while it runs');
    expect(session.busy, isNull);
    expect(session.stale, <String>{'npc:town/guard'});
    final List<String> messages = <String>[for (final LiveNotice notice in session.log) notice.message];
    expect(messages.last, 'Resynced with the server: 1 file refreshed. 1 file changed on the server. Compare it before Apply.');
    expect(messages.where((String message) => message.startsWith('Updated')), isEmpty, reason: 'one line for the whole resync');
  });

  test('should say a resync found nothing changed', () async {
    final FakeSubscription stream = network.lastStream;
    await stream.end('limit');
    await settle();
    expect(session.log.last.message, 'Resynced with the server; nothing changed while disconnected.');
  });

  test('should read the whole catalog again on Reload and reconcile what the server changed unheard', () async {
    server.put(DocumentKind.npc, 'town/smith', <String, Object?>{'schemaVersion': 1, 'id': 'smith', 'group': 'town', 'name': 'Smith'});
    network.lastStream.emit(<String, Object?>{
      'type': 'catalog',
      'documents': <Object?>[server.version(server.documents['npc:town/smith']!)],
    });
    await settle();
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    // Changes no event told this editor about.
    server.documents.remove('npc:town/baker');
    server.documents.remove('npc:town/guard');
    server.put(DocumentKind.npc, 'town/smith', <String, Object?>{'schemaVersion': 1, 'id': 'smith', 'group': 'town', 'name': 'Blacksmith'});
    server.put(DocumentKind.npc, 'town/newcomer', <String, Object?>{'schemaVersion': 1, 'id': 'newcomer', 'group': 'town', 'name': 'Newcomer'});
    int catalogReads = 0;
    server.before = (ApiRequest request) {
      if (request.path.startsWith('/v1/catalog')) catalogReads++;
    };
    final List<String?> busy = <String?>[];
    session.addListener(() => busy.add(session.busy));

    await session.loadCatalog();
    await settle();

    expect(catalogReads, 1);
    expect(busy, contains('Reloading'));
    expect(session.catalog.map((CatalogEntry entry) => entry.id), <String>['town/newcomer', 'town/smith']);
    expect(store.document(DocumentKind.npc, 'town/baker'), isNull, reason: 'a clean copy the server deleted goes');
    expect(store.libraryEntry(DocumentKind.npc, 'town/baker'), isNull);
    expect(store.workspace!.server!.bases.containsKey('npc:town/baker'), isFalse);
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['name'], 'Captain', reason: 'a draft is never dropped');
    expect(store.libraryEntry(DocumentKind.npc, 'town/guard')!.stale, isTrue);
    expect((store.document(DocumentKind.npc, 'town/smith')!.json! as Map<String, Object?>)['name'], 'Blacksmith');
    expect(store.libraryEntry(DocumentKind.npc, 'town/newcomer')!.name, 'Newcomer');
    expect(session.log.last.message, 'Reloaded the catalog: 1 new, 2 removed, 1 refreshed. 1 file changed on the server. Compare it before Apply.');
  });

  test('should say a Reload found nothing changed', () async {
    await session.loadCatalog();
    await settle();
    expect(session.log.last.message, 'Reloaded the catalog; nothing changed.');
  });

  test('should not call the first connect a resync', () async {
    expect(session.log.map((LiveNotice notice) => notice.message), isNot(contains(startsWith('Resynced'))));
  });

  test('should report a change set that never reached the server after a reconnect', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    network.down.add(ConnectionPath.direct);
    await session.apply();
    await settle();
    expect(connection.status.online, isTrue);
    expect(store.workspace!.server!.pending, isEmpty);
    expect(session.drafts.single.state, DraftState.modified);
    expect(session.log.map((LiveNotice notice) => notice.message), contains(contains('never reached the server')));
  });

  test('should refresh a clean document and mark an edited one stale on catalog events', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    server
      ..put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sentry'})
      ..put(DocumentKind.npc, 'town/baker', <String, Object?>{'schemaVersion': 1, 'id': 'baker', 'group': 'town', 'name': 'Master Baker'});
    network.lastStream.emit(<String, Object?>{
      'type': 'catalog',
      'documents': <Object?>[server.version(server.documents['npc:town/guard']!), server.version(server.documents['npc:town/baker']!)],
    });
    await settle();
    expect((store.document(DocumentKind.npc, 'town/baker')!.json! as Map<String, Object?>)['name'], 'Master Baker');
    expect(session.stateOf(DocumentKind.npc, 'town/baker'), DraftState.clean);
    expect(session.stale, <String>{'npc:town/guard'});
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['name'], 'Captain');
    await session.merge('npc:town/guard');
    expect(session.conflicts['npc:town/guard']!.merge.conflicts.single.path, r'$.name');
  });

  test('should mark a document stale when the event comes while its edit is still being stored', () async {
    await openAll();
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sentry'});
    repository.hold = Completer<void>();
    final Future<void> writing = edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    network.lastStream.emit(<String, Object?>{
      'type': 'catalog',
      'documents': <Object?>[server.version(server.documents['npc:town/guard']!)],
    });
    await settle();
    repository.hold!.complete();
    repository.hold = null;
    await writing;
    await settle();
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['name'], 'Captain');
    expect(session.stale, <String>{'npc:town/guard'});
  });

  test('should not offer to delete a stale draft whose server copy could not be read for the merge', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sentry'});
    network.lastStream.emit(<String, Object?>{'type': 'catalog', 'documents': <Object?>[server.version(server.documents['npc:town/guard']!)]});
    await settle();
    expect(session.stale, <String>{'npc:town/guard'});
    server.refused['npc:town/guard'] = 'too-large';
    await session.merge('npc:town/guard');
    expect(session.conflicts, isEmpty, reason: 'an unreadable server copy is not a deletion');
    expect(session.log.last.message, contains('Could not read the server copy'));
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['name'], 'Captain');
  });

  test('should take the catalog event of its own spawn quietly, as no change from elsewhere', () async {
    await openAll();
    // The event may come before the answer, as the fake server sends it.
    server.before = (ApiRequest request) {
      if (!request.path.endsWith('/despawn')) return;
      scheduleMicrotask(() => network.lastStream.emit(<String, Object?>{
            'type': 'catalog',
            'documents': <Object?>[<String, Object?>{...server.version(server.documents['npc:town/guard']!), 'source': 'editor'}],
          }));
    };
    await session.spawnNpcs(<String>['town/guard'], spawn: false);
    await settle();
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['spawned'], isFalse);
    expect(session.stateOf(DocumentKind.npc, 'town/guard'), DraftState.clean);
    expect(session.log.last.message, 'Despawned 1 NPC on the server.');
    expect(session.log.map((LiveNotice notice) => notice.message), isNot(contains(contains('changed on the server'))));
  });

  test('should undo an applied change set through the server', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    await session.apply();
    final String changeId = store.workspace!.server!.history.single.changeId;
    await session.undo(changeId);
    expect((server.documents['npc:town/guard']!['source']! as Map<String, Object?>)['name'], 'Guard');
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['name'], 'Guard');
    expect(store.workspace!.server!.history.first.undone, isTrue);
    expect(session.drafts, isEmpty);
  });

  test('should not call its own apply or undo a change on the server', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    await session.apply();
    void catalogEvent() => network.lastStream.emit(<String, Object?>{
          'type': 'catalog',
          'documents': <Object?>[server.version(server.documents['npc:town/guard']!)],
        });
    catalogEvent();
    await settle();
    // The undo's catalog event lands while the editor fetches what it wrote.
    server.before = (ApiRequest request) {
      if (request.path != '/v1/documents/read') return;
      server.before = null;
      catalogEvent();
    };
    await session.undo(store.workspace!.server!.history.single.changeId);
    await settle();
    catalogEvent();
    await settle();
    final List<String> messages = <String>[for (final LiveNotice notice in session.log) notice.message];
    expect(messages, contains(startsWith('Undid')));
    expect(messages.where((String message) => message.startsWith('Updated')), isEmpty);
  });

  test('should still report a change made elsewhere after its own undo', () async {
    await openAll();
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    await session.apply();
    await session.undo(store.workspace!.server!.history.single.changeId);
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sentry'});
    network.lastStream.emit(<String, Object?>{
      'type': 'catalog',
      'documents': <Object?>[server.version(server.documents['npc:town/guard']!)],
    });
    await settle();
    expect(session.log.last.message, 'Updated 1 file from the server.');
    expect((store.document(DocumentKind.npc, 'town/guard')!.json! as Map<String, Object?>)['name'], 'Sentry');
  });

  test('should announce documents the server gained, not ones it changed or this editor wrote', () async {
    await openAll();
    final List<List<String>> heard = <List<String>>[];
    session.arrivals.listen((List<DocumentRef> refs) => heard.add(<String>[for (final DocumentRef ref in refs) ref.key]));
    server.put(DocumentKind.inventory, 'town:counter', <String, Object?>{'schemaVersion': 1, 'revision': 1, 'rows': 3});
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sentry'});
    network.lastStream.emit(<String, Object?>{
      'type': 'catalog',
      'documents': <Object?>[server.version(server.documents['inventory:town:counter']!), server.version(server.documents['npc:town/guard']!)],
    });
    await settle();
    expect(heard, <List<String>>[<String>['inventory:town:counter']]);
    expect(store.libraryEntry(DocumentKind.inventory, 'town:counter'), isNotNull, reason: 'the library keeps it whatever the mode');
  });

  test('should tell what a file was and is when somebody else wrote it, but not after its own work', () async {
    await openAll();
    final List<UpdatedFile> heard = <UpdatedFile>[];
    session.updates.listen(heard.addAll);
    void catalogEvent() => network.lastStream.emit(<String, Object?>{
          'type': 'catalog',
          'documents': <Object?>[server.version(server.documents['npc:town/guard']!)],
        });
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Captain');
    await session.apply();
    catalogEvent();
    await settle();
    expect(heard, isEmpty, reason: 'it was written from here');
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sentry'});
    catalogEvent();
    await settle();
    expect(heard, hasLength(1));
    expect(heard.single.key, 'npc:town/guard');
    expect((heard.single.before! as Map<String, Object?>)['name'], 'Captain');
    expect((heard.single.after! as Map<String, Object?>)['name'], 'Sentry');
    await edit('town/guard', (Map<String, Object?> json) => json..['name'] = 'Watchman');
    server.put(DocumentKind.npc, 'town/guard', <String, Object?>{'schemaVersion': 1, 'id': 'guard', 'group': 'town', 'name': 'Sentinel'});
    catalogEvent();
    await settle();
    expect(heard, hasLength(1), reason: 'the version here stays until somebody decides');
  });

  test('should send deletions and creations in one change set', () async {
    await openAll();
    await store.commit(documents: <DocumentChange>[
      const DocumentChange(DocumentKind.npc, 'town/baker', null),
      DocumentChange(DocumentKind.npc, 'town/smith', prettyJson(<String, Object?>{'schemaVersion': 1, 'id': 'smith', 'group': 'town', 'name': 'Smith'})),
    ]);
    expect(session.drafts.map((DraftChange draft) => draft.state), unorderedEquals(<DraftState>[DraftState.created, DraftState.deleted]));
    await session.apply();
    expect(server.documents.containsKey('npc:town/baker'), isFalse);
    expect(server.documents.containsKey('npc:town/smith'), isTrue);
    expect(store.workspace!.server!.bases.keys, unorderedEquals(<String>['npc:town/guard', 'npc:town/smith']));
    expect(session.drafts, isEmpty);
  });

  test('should send a moved NPC as one move and undo it back', () async {
    server.put(DocumentKind.npc, 'town/crier', <String, Object?>{'schemaVersion': 1, 'uuid': '3b5d1f0e-8c2a-4e7b-9a61-0c4d2e8f1a35', 'id': 'crier', 'group': 'town', 'name': 'Crier'});
    await session.loadCatalog();
    await openAll();
    final int? before = store.libraryCounts()[DocumentKind.npc];
    final AnimusDocument crier = store.document(DocumentKind.npc, 'town/crier')!;
    final Map<String, Object?> moved = <String, Object?>{...crier.json! as Map<String, Object?>, 'group': 'town/market'};
    await store.commit(documents: <DocumentChange>[
      const DocumentChange(DocumentKind.npc, 'town/crier', null),
      DocumentChange(DocumentKind.npc, 'town/market/crier', prettyJson(moved), path: 'npcs/town/market/crier.json'),
    ]);
    final DraftChange draft = session.drafts.single;
    expect(draft.state, DraftState.moved);
    expect(store.libraryCounts()[DocumentKind.npc], before, reason: 'a moved NPC counts once, as the list shows it once');
    expect(<String>[for (final LibraryEntry entry in store.library(DocumentKind.npc)) entry.id], allOf(contains('town/market/crier'), isNot(contains('town/crier'))));
    expect(store.libraryEntry(DocumentKind.npc, 'town/market/crier')!.draft, DraftState.moved);
    expect(draft.from, 'town/crier');
    expect(draft.change!['from'], <String, Object?>{'id': 'town/crier'});
    expect(draft.change!['baseRevision'], 1);
    expect(session.stateOf(DocumentKind.npc, 'town/market/crier'), DraftState.moved);
    await session.apply();
    expect(server.documents.containsKey('npc:town/crier'), isFalse);
    expect(server.documents['npc:town/market/crier']!['revision'], 2);
    expect(store.workspace!.server!.bases.keys, isNot(contains('npc:town/crier')));
    expect(store.workspace!.server!.bases['npc:town/market/crier']!.revision, 2);
    expect(session.drafts, isEmpty);
    expect(session.log.last.message, contains('1 moved'));
    await session.undo(store.workspace!.server!.history.last.changeId);
    expect(server.documents.containsKey('npc:town/crier'), isTrue);
    expect(server.documents.containsKey('npc:town/market/crier'), isFalse);
    expect(store.document(DocumentKind.npc, 'town/crier'), isNotNull);
    expect(store.document(DocumentKind.npc, 'town/market/crier'), isNull);
    expect(session.drafts, isEmpty);
  });

  test('should persist the binding with the workspace', () async {
    await openAll();
    final WorkspaceSnapshot decoded = (await repository.load(store.workspace!.id))!;
    expect(decoded.server!.bases['npc:town/guard']!.hash, store.workspace!.server!.bases['npc:town/guard']!.hash);
  });
}
