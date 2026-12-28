import 'dart:typed_data';

import 'package:animus_editor/host/editor_host.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/page_activity.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/editor_services.dart';
import 'package:animus_editor/state/editor_store.dart' show StoreOpening;
import 'package:animus_editor/state/server_hub.dart';
import 'package:animus_editor/state/workspace_coordination.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:animus_editor/state/workspace_route.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'support/fake_transport.dart';
import 'support/memory_host.dart';

void main() {
  late FakeNetwork network;
  late MemoryHost host;
  late EditorServices services;

  MemoryHost paired({WorkspaceRecords? records, WorkspaceEvents? events}) {
    final MemoryHost made = MemoryHost(
      records: records,
      events: events,
      transports: (ConnectionPath path, String url, String fingerprint) => network.open(path, url),
    );
    ServerProfileStore(local: made.settings, session: made.visit)
      ..save(<ServerProfile>[profile])
      ..saveToken(profile, token);
    return made;
  }

  setUp(() {
    network = FakeNetwork(serverHandler());
    host = paired();
    services = EditorServices(host);
  });

  tearDown(() async {
    await services.dispose();
    PageActivity.hidden = false;
  });

  test('should open the workspace an address names and close it on the start page', () async {
    final WorkspaceSnapshot town = await services.store.openFiles('Town', fixtureFiles('export'));
    expect(host.keepAsked, 1, reason: 'the first workspace asks the browser to keep it');
    await services.show(const HomeRoute());
    expect(services.store.workspace, isNull);
    await services.show(KindListRoute(town.id, DocumentKind.shop));
    expect(services.store.workspace!.id, town.id);
    expect(services.session, isNull, reason: 'no server behind it');
  });

  test('should make the workspace of a paired server on its first address and run live editing for it', () async {
    final List<Object?> heard = <Object?>[];
    services.addListener(() => heard.add(services.session));
    await services.show(WorkspaceRoute(ServerHub.workspaceIdOf(profile.id)));
    await settle();
    expect(services.store.workspace!.name, profile.name);
    expect(services.session!.serverId, profile.id);
    expect(heard, contains(services.session));
    expect(network.opened, isNotEmpty);

    await services.show(const HomeRoute());
    expect(services.session, isNull);
  });

  test('should end live editing when its server is forgotten, and take it up again with it', () async {
    await services.show(WorkspaceRoute(ServerHub.workspaceIdOf(profile.id)));
    await settle();
    final ForgottenServer forgotten = services.hub.forget(profile.id)!;
    await settle();
    expect(services.session, isNull);
    services.hub.restore(forgotten);
    await settle();
    expect(services.session!.connection.status.online, isTrue);
  });

  test('should end at the start the pairings that were given up while their server was away', () async {
    services.hub.profiles.keepLeaving(profile, token);
    final EditorServices next = EditorServices(host);
    addTearDown(next.dispose);
    await settle();
    expect(network.sentTo('/v1/token').single.$2.method, 'DELETE');
    expect(next.hub.profiles.leaving(), isEmpty);
  });

  test('should wake the servers with the page and count it as hidden with it', () async {
    await services.show(WorkspaceRoute(ServerHub.workspaceIdOf(profile.id)));
    await settle();
    host.page.report(hidden: true);
    expect(PageActivity.hidden, isTrue);
    host.page.report(hidden: false);
    expect(PageActivity.hidden, isFalse);
  });

  test('should ask before leaving only while an edit is not stored', () async {
    await services.store.openFiles('Town', fixtureFiles('export'));
    expect(host.asksBeforeLeaving, services.store.hasPendingWork);
  });

  test('should say when another tab deleted the open workspace', () async {
    final MemoryWorkspaceRecords records = MemoryWorkspaceRecords();
    final SharedWorkspaceEvents tabs = SharedWorkspaceEvents();
    final EditorServices here = EditorServices(paired(records: records, events: tabs.tab()));
    final EditorServices there = EditorServices(paired(records: records, events: tabs.tab()));
    addTearDown(here.dispose);
    addTearDown(there.dispose);
    int gone = 0;
    here.workspaceGone.listen((void _) => gone++);
    final WorkspaceSnapshot town = await here.store.openFiles('Town', const <String, Uint8List>{});
    await settle();
    await there.store.deleteWorkspace(town.id);
    await settle();
    expect(gone, 1);
    expect(here.store.workspace, isNull);
  });

  test('should work without storage and say so', () {
    final EditorHost bare = MemoryHost(storage: false);
    final EditorServices private = EditorServices(bare);
    addTearDown(private.dispose);
    expect(private.store.persistent, isFalse);
  });
}
