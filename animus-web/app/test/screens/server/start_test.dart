import 'dart:typed_data';

import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/editor_services.dart';
import 'package:animus_editor/state/editor_store.dart' show StoreLibrary, StoreOpening;
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../fixtures.dart';
import '../../support/fake_transport.dart';
import '../../support/memory_host.dart';
import '../../support/page.dart';

void main() {
  late TestPage page;
  late FakeNetwork network;

  tearDown(() => page.close());

  /// Opens Start in a browser that keeps a workspace for each of [names], and
  /// a server when it is [paired].
  Future<void> open({List<String> names = const <String>[], bool paired = false, double width = 1440, double height = 900}) async {
    final MemoryWorkspaceRecords stored = MemoryWorkspaceRecords();
    for (final String name in names) {
      final EditorServices services = EditorServices(MemoryHost(records: stored));
      await services.store.openFiles(name, fixtureFiles('export'));
      await services.dispose();
    }
    network = FakeNetwork(serverHandler());
    page = await TestPage.open(
      address: '/',
      width: width,
      height: height,
      hostOf: (String address, WorkspaceRecords _) {
        final MemoryHost host = MemoryHost(address: address, records: stored, folder: siteFolder, transports: (ConnectionPath path, String url, String fingerprint) => network.open(path, url));
        if (paired) {
          ServerProfileStore(local: host.settings, session: host.visit)
            ..save(const <ServerProfile>[profile])
            ..saveToken(profile, token);
        }
        return host;
      },
    );
  }

  Future<void> tap(PageFind control) async {
    control.tap();
    await page.settle();
  }

  PageFind row(String name) => page.driver.button(RegExp('^$name'));

  test('should lead a first visit to pairing, a folder, a zip or an example', () async {
    await open();
    page.driver.heading('Pair a server').mustExist();
    page.driver.field('Pairing link').mustExist();
    page.driver.text('/animus editor pair').mustExist();
    for (final String way in <String>['Open folder', 'Open zip', 'Blank workspace', 'Import']) {
      row(way).mustExist();
    }
    page.driver.mustBeSound();
    page.driver.field('Pairing link').edit('https://example.org/');
    page.driver.text('This is not a pairing link.').mustExist();
    expect('${page.driver.field('Pairing link')}', contains('invalid'));
  });

  test('should show an example in large, then open it', () async {
    await open();
    final PageFind example = row('Innkeeper').first;
    await tap(example);
    expect(page.address, '/');
    page.driver.byId('start-open-character').mustExist();
    await tap(example);
    expect(page.address, contains('/npc/'));
    expect(page.editor.store.workspace?.name, 'Examples');
  });

  test('should make a blank workspace and ask for its first NPC', () async {
    await open();
    await tap(row('Blank workspace'));
    expect(page.editor.store.workspace?.name, 'New workspace');
    page.driver.dialog('New NPC').mustExist();
  });

  test('should open a picked zip, and say so when it holds no files of the plugin', () async {
    await open();
    page.driver.desk.picks.add(<PageFile>[PageFile.memory('notes.txt', Uint8List(3))]);
    await tap(row('Open folder'));
    expect(page.address, '/');
    page.driver.button('Open folder').mustExist();
    page.driver.desk.picks.add(<PageFile>[
      for (final MapEntry<String, Uint8List> file in fixtureFiles('export').entries) PageFile.memory('Animus/${file.key}', file.value),
    ]);
    await tap(row('Open folder').first);
    expect(page.editor.store.library(DocumentKind.npc), isNotEmpty);
    page.driver.text(RegExp('^Opened ')).mustExist();
  });

  test('should list what this browser keeps, rename, duplicate, delete and restore it', () async {
    await open(names: <String>['Harbor']);
    page.driver.heading('In this browser').mustExist();
    row('Harbor').secondaryTap();
    page.driver.menuItem('Rename').tap();
    await page.settle();
    page.driver.focused.edit('Pier');
    page.driver.press('Enter');
    await page.settle();
    row('Pier').mustExist();
    row('Pier').secondaryTap();
    page.driver.menuItem('Duplicate').tap();
    await page.settle();
    expect(page.editor.store.workspaces, hasLength(2));
    row('Pier').first.secondaryTap();
    page.driver.menuItem('Delete workspace').tap();
    await page.settle();
    page.driver.dialog().mustExist();
    page.driver.press('Escape');
    await page.settle();
    expect(page.editor.store.workspaces, hasLength(2));
    row('Pier').first.secondaryTap();
    page.driver.menuItem('Delete workspace').tap();
    await page.settle();
    await tap(page.driver.dialog().button(RegExp('Delete')).last);
    expect(page.editor.store.workspaces, hasLength(1));
    await tap(page.driver.byId('start-restore'));
    expect(page.editor.store.workspaces, hasLength(2));
  });

  test('should list a paired server once with its state, and forget it', () async {
    await open(paired: true, names: <String>['Harbor']);
    page.driver.heading('Servers').mustExist();
    final PageFind town = row(r'Town(?! guard)');
    expect(town.count, 1);
    expect(town.words, contains('Online'));
    // One question each, and no connection that stays open.
    expect(network.streams, isEmpty);
    page.driver.button('Pair a server').mustExist();
    town.secondaryTap();
    page.driver.menuItem('Forget server').tap();
    await page.settle();
    page.driver.dialog().mustBeGone();
    expect(page.editor.hub.servers, isEmpty);
    row(r'Town(?! guard)').mustBeGone();
    await tap(page.driver.button('Undo'));
    expect(row(r'Town(?! guard)').words, contains('Online'));
  });

  test('should walk the columns with the arrow keys', () async {
    await open(names: <String>['Harbor']);
    page.driver.byId('start-folder').focus();
    page.driver.press('ArrowRight');
    await page.settle();
    expect(page.driver.focused.name, startsWith('Harbor'));
    page.driver.press('ArrowLeft');
    await page.settle();
    expect(page.driver.focused.name, 'Pair a server');
  });

  test('should fit a phone and a short window', () async {
    await open(names: <String>['Harbor'], width: 390);
    page.driver.mustBeSound();
    row('Harbor').mustExist();
    page.driver.resize(740, 380);
    await page.settle();
    page.driver.mustBeSound();
  });
}
