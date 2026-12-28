import 'dart:async';
import 'dart:convert';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/offline/new_documents.dart';
import 'package:animus_editor/logic/offline/sync_plan.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/server_connection.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/catalog_entry.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:animus_editor/state/workspace_sync.dart';
import 'package:test/test.dart';

import 'live_session_test.dart' show HeldRepository, MiniServer;
import 'support/fake_transport.dart';

void main() {
  late HeldRepository repository;
  late EditorStore store;
  late MemoryKeyValueStore records;
  late MiniServer server;
  late FakeNetwork network;
  late ServerConnection connection;
  late WorkspaceSnapshot first;
  late WorkspaceSnapshot second;

  const String guard = 'town/guard';
  const String key = 'npc:$guard';
  const String pushId = 'first-push';
  final JsonMap npc = newNpc(const NpcSeed(name: 'Guard', group: 'town'), uuid: '00000000-0000-4000-8000-000000000001');

  Future<void> edit(String name) =>
      store.commit(documents: <DocumentChange>[DocumentChange(DocumentKind.npc, guard, prettyJson(<String, Object?>{...npc, 'name': name}))]);

  Future<JsonMap> stored(String workspaceId) async => asMap((await repository.load(workspaceId))!.byKey[key]?.json);

  WorkspaceSync sync({bool Function()? targetIsCurrent}) => WorkspaceSync(
        store: store,
        workspaceId: first.id,
        connection: connection,
        records: records,
        targetIsCurrent: targetIsCurrent,
        newKey: () => pushId,
      );

  String recordKey(WorkspaceSnapshot workspace, [String? serverId]) => WorkspaceSync.recordKey(workspace.id, serverId ?? profile.id);

  String pendingRecord(String id, {String? serverId}) => jsonEncode(
        PendingPush(serverId: serverId ?? profile.id, idempotencyKey: id, documents: <String>[key], sentAt: DateTime.utc(2026)).toJson(),
      );

  (Future<void>, void Function()) holdRequest(bool Function(ApiRequest request) matches) {
    final Completer<void> started = Completer<void>();
    final Completer<void> release = Completer<void>();
    network.gate = (ConnectionPath path, ApiRequest request) async {
      if (!matches(request)) return;
      started.complete();
      await release.future;
    };
    return (started.future, release.complete);
  }

  setUp(() async {
    repository = HeldRepository();
    int id = 0;
    store = EditorStore(repository: repository, schemas: SharedSchemas.embedded, newId: () => 'ws-${++id}');
    second = await store.createWorkspace('Second');
    await edit('Second guard');
    first = await store.createWorkspace('First');
    records = MemoryKeyValueStore();
    server = MiniServer();
    network = FakeNetwork(serverHandler(rest: server.handle));
    connection = ServerConnection(profile: profile, token: token, open: network.open, delay: Waits().call);
    await connection.connect();
  });

  tearDown(() => connection.dispose());

  Future<List<CatalogEntry>> pullEntries(WorkspaceSync transfer) {
    server.put(DocumentKind.npc, guard, npc);
    return transfer.catalog();
  }

  test('pull leaves both workspaces untouched after switching during a read', () async {
    final WorkspaceSync transfer = sync();
    final List<CatalogEntry> entries = await pullEntries(transfer);
    final (Future<void> reading, void Function() reply) = holdRequest((ApiRequest request) => request.path == '/v1/documents/read');
    final Future<({int written, int kept})> pull = transfer.pull(entries, takeServer: false);
    final Future<void> failed = expectLater(pull, throwsA(isA<SyncFailure>()));
    await reading;
    await store.openWorkspace(second.id);
    reply();
    await failed;
    expect(await stored(first.id), isEmpty);
    expect((await stored(second.id))['name'], 'Second guard');
  });

  test('pull refuses to save over an edit that was queued before it, and another workspace opens after both', () async {
    final WorkspaceSync transfer = sync();
    final List<CatalogEntry> entries = await pullEntries(transfer);
    final Completer<void> release = repository.hold = Completer<void>();
    final Future<void> earlier = store.commit(documents: const <DocumentChange>[DocumentChange(DocumentKind.shop, 'market', '{}')]);
    final Future<({int written, int kept})> pull = transfer.pull(entries, takeServer: false);
    final Future<void> failed = expectLater(pull, throwsA(isA<SyncFailure>()));
    await settle();
    final Future<bool> opening = store.openWorkspace(second.id);
    await settle();
    expect(store.workspace!.id, first.id);
    release.complete();
    await earlier;
    await failed;
    expect(await opening, isTrue);
    expect(store.workspace!.id, second.id);
    expect(await stored(first.id), isEmpty);
    expect((await stored(second.id))['name'], 'Second guard');
  });

  test('a pull already saving ends in its own workspace before the next one opens', () async {
    final WorkspaceSync transfer = sync();
    final List<CatalogEntry> entries = await pullEntries(transfer);
    final Completer<void> release = repository.hold = Completer<void>();
    final Future<({int written, int kept})> pull = transfer.pull(entries, takeServer: false);
    await settle();
    expect(store.saving, isTrue);
    final Future<bool> opening = store.openWorkspace(second.id);
    release.complete();
    expect((await pull).written, 1);
    expect(await opening, isTrue);
    expect(store.workspace!.id, second.id);
    expect((await stored(first.id))['name'], 'Guard');
    expect((await stored(second.id))['name'], 'Second guard');
    await store.openWorkspace(first.id);
    await store.undo();
    expect(await stored(first.id), isEmpty);
  });

  test('a push reply clears only the initiating journal after switching workspaces', () async {
    await edit('Guard');
    final WorkspaceSync transfer = sync();
    final List<PushEntry> selection = (await transfer.comparePush()).where(SyncState.added);
    final (Future<void> sending, void Function() reply) = holdRequest((ApiRequest request) => request.method == 'POST' && request.path == '/v1/changes');
    final Future<PushResult> push = transfer.push(selection);
    await sending;
    expect(transfer.pending?.idempotencyKey, pushId);
    final String secondRecord = pendingRecord('second-push');
    records.write(recordKey(second), secondRecord);
    await store.openWorkspace(second.id);
    await edit('Guard');
    final JsonMap secondBefore = await stored(second.id);
    reply();
    expect(await push, isA<PushApplied>());
    expect(records.read(recordKey(first)), isNull);
    expect(records.read(recordKey(second)), secondRecord);
    expect(await stored(second.id), secondBefore);
    await store.openWorkspace(first.id);
    expect((await sync().comparePush()).entries.single.state, SyncState.same);
  });

  test('a checked legacy push leaves a newer target journal alone', () async {
    final String legacy = WorkspaceSync.recordKey(first.id);
    final String original = pendingRecord('earlier-push');
    records.write(legacy, original);
    final WorkspaceSync transfer = sync();
    final (Future<void> checking, void Function() reply) = holdRequest((ApiRequest request) => request.path == '/v1/changes/earlier-push');
    final Future<PushResult?> check = transfer.checkPending();
    await checking;
    final String next = pendingRecord('replacement-push');
    records.write(legacy, next);
    reply();
    expect(await check, isA<PushLost>());
    expect(records.read(legacy), next);
  });

  test('push leaves a legacy record for another server alone', () async {
    await edit('Guard');
    final String legacy = WorkspaceSync.recordKey(first.id);
    final String other = pendingRecord('elsewhere', serverId: 'another-server');
    records.write(legacy, other);
    final WorkspaceSync transfer = sync();
    final List<PushEntry> selection = (await transfer.comparePush()).where(SyncState.added);
    expect(await transfer.push(selection), isA<PushApplied>());
    expect(records.read(legacy), other);
    expect(records.read(recordKey(first)), isNull);
  });

  test('a push sends nothing if its target or selected files changed', () async {
    await edit('Guard');
    bool currentTarget = true;
    final WorkspaceSync transfer = sync(targetIsCurrent: () => currentTarget);
    final List<PushEntry> selection = (await transfer.comparePush()).where(SyncState.added);
    currentTarget = false;
    await expectLater(transfer.push(selection), throwsA(isA<SyncFailure>()));
    currentTarget = true;
    await edit('Changed guard');
    await expectLater(transfer.push(selection), throwsA(isA<SyncFailure>()));
    expect(server.applied, 0);
    expect(transfer.pending, isNull);
  });
}
