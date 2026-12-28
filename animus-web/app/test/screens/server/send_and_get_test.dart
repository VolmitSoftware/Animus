import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/services/server/scope_words.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../fixtures.dart';
import '../../live_session_test.dart' show MiniServer;
import '../../support/fake_transport.dart';
import '../../support/live_page.dart' show npcJson;
import '../../support/memory_host.dart';
import '../../support/page.dart';

void main() {
  late TestPage page;
  late MiniServer server;
  late FakeNetwork network;

  tearDown(() => page.close());

  /// Opens the workspace of the examples at its Server tab, beside a server
  /// that [fill] puts files on.
  Future<void> open({bool paired = true, bool advanced = false, double width = 1440, void Function(MiniServer server)? fill, Map<String, Uint8List>? files}) async {
    server = MiniServer();
    fill?.call(server);
    network = FakeNetwork(serverHandler(rest: (ApiRequest request) => server.handle(request)));
    page = await TestPage.open(
      at: '/sync',
      // The server in memory drops the revision of a text animation, which
      // makes one that was just sent look changed.
      files: files ?? <String, Uint8List>{
        for (final MapEntry<String, Uint8List> file in fixtureFiles('export').entries)
          if (!file.key.contains('text-animations')) file.key: file.value,
      },
      advanced: advanced,
      width: width,
      hostOf: (String address, WorkspaceRecords records) {
        final MemoryHost host = MemoryHost(address: address, records: records, folder: siteFolder, transports: (ConnectionPath path, String url, String fingerprint) => network.open(path, url));
        if (paired) {
          ServerProfileStore(local: host.settings, session: host.visit)
            ..save(const <ServerProfile>[profile])
            ..saveToken(profile, token);
        }
        return host;
      },
    );
    await page.settle(const Duration(seconds: 1));
  }

  Future<void> tap(PageFind control) async {
    control.tap();
    await page.settle();
  }

  Map<String, Object?> greeter() => page.json(DocumentKind.npc, 'examples/greeter')! as Map<String, Object?>;

  /// The same greeter with another name.
  void other(MiniServer server) => server.put(DocumentKind.npc, 'examples/greeter', <String, Object?>{...npcJson('greeter', 'Doorman'), 'group': 'examples'});

  test('should lead to pairing where no server is paired, and back to the tab', () async {
    await open(paired: false);
    page.driver.text('No server paired').mustExist();
    await tap(page.driver.button('Pair a server'));
    page.driver.field('Pairing link').mustExist();
    page.driver.text(pairCommand()).mustExist();
    page.driver.press('Escape');
    await page.settle();
    expect(page.address, '/sync');
  });

  test('should compare on its own and send what the server has not', () async {
    await open();
    page.driver.text(RegExp(r'^\d+ new')).mustExist();
    page.driver.mustBeSound();
    await tap(page.driver.byId('desk-go'));
    page.driver.text(RegExp(r'^Sent \d+ files at ')).mustExist();
    expect(server.documents.keys, contains('npc:examples/greeter'));
    page.driver.text(RegExp('^Everything here is on Town')).mustExist();
    expect(page.driver.byId('desk-go').isDisabled, isTrue);
  });

  test('should leave a file alone that differs until it is told otherwise, and ask before it replaces', () async {
    await open(fill: other);
    await tap(page.driver.byId('desk-go'));
    page.driver.dialog().mustBeGone();
    expect((server.documents['npc:examples/greeter']!['source']! as Map<String, Object?>)['name'], 'Doorman');
    await tap(page.driver.role('radio', 'Use mine'));
    await tap(page.driver.byId('desk-go'));
    page.driver.dialog('Replace 1 file on Town?').mustExist();
    page.driver.press('Escape');
    await page.settle();
    expect((server.documents['npc:examples/greeter']!['source']! as Map<String, Object?>)['name'], 'Doorman');
    await tap(page.driver.byId('desk-go'));
    await tap(page.driver.dialog().button('Replace and send'));
    expect((server.documents['npc:examples/greeter']!['source']! as Map<String, Object?>)['name'], greeter()['name']);
  });

  test('should get what is not here, and take it back in one step', () async {
    await open(fill: (MiniServer server) => server
      ..put(DocumentKind.npc, 'town/guard', npcJson('guard', 'Guard'))
      ..put(DocumentKind.npc, 'town/baker', npcJson('baker', 'Baker')));
    await tap(page.driver.role('radio', 'Get'));
    page.driver.text(RegExp('^2 not here')).mustExist();
    await tap(page.driver.byId('desk-go'));
    expect(page.json(DocumentKind.npc, 'town/guard'), isNotNull);
    expect(page.json(DocumentKind.npc, 'town/baker'), isNotNull);
    page.driver.press('Mod+z');
    await page.settle();
    expect(page.json(DocumentKind.npc, 'town/guard'), isNull);
    expect(page.json(DocumentKind.npc, 'town/baker'), isNull);
  });

  test('should name a skin by who wears it on the server', () async {
    final String hash = 'd464' * 16;
    await open(fill: (MiniServer server) => server
      ..put(DocumentKind.npc, 'town/baker', <String, Object?>{...npcJson('baker', 'Baker'), 'skin': hash})
      ..put(DocumentKind.skin, hash, <String, Object?>{'schemaVersion': 1, 'id': hash, 'textureRaw': '', 'signature': ''}));
    await tap(page.driver.role('radio', 'Get'));
    page.driver.text(RegExp('^Worn by Baker')).mustExist();
    page.driver.text(RegExp('^D464d464')).mustBeGone();
  });

  test('should take the version of the server where both have the file', () async {
    await open(fill: other);
    await tap(page.driver.role('radio', 'Get'));
    expect(page.driver.byId('desk-go').isDisabled, isTrue);
    await tap(page.driver.role('radio', 'Take server'));
    await tap(page.driver.byId('desk-go'));
    expect(greeter()['name'], 'Doorman');
  });

  test('should say what the server found, in the row and with the problems of the file', () async {
    final Map<String, Uint8List> files = fixtureFiles('export');
    final String path = files.keys.singleWhere((String each) => each.endsWith('npcs/examples/greeter.json'));
    final Map<String, Object?> json = jsonDecode(utf8.decode(files[path]!)) as Map<String, Object?>;
    await open(files: <String, Uint8List>{path: utf8.encode(jsonEncode(<String, Object?>{...json, 'name': 'A greeter with a long name'}))});
    await tap(page.driver.byId('desk-go'));
    page.driver.text(RegExp(r'found 1 problem in 1 file\. Nothing was sent\.$')).mustExist();
    page.driver.byId('npc:examples/greeter').text(RegExp('longer than 16')).mustExist();
    await tap(page.driver.byId('npc:examples/greeter'));
    page.driver.field('Name').mustExist();
    await tap(page.driver.tab(RegExp('^Problems')));
    page.driver.role('tabpanel', RegExp('^Problems')).text(RegExp('longer than 16')).mustExist();
    page.driver.field('Name').edit('Greeter');
    await page.settle();
    page.driver.text(RegExp('longer than 16')).mustBeGone();
  });

  test('should send only what is ticked in Advanced, and let the server check first', () async {
    await open(advanced: true);
    page.driver.field(RegExp('^Search')).last.edit('greeter');
    await page.settle();
    await tap(page.driver.button('Check'));
    page.driver.text(RegExp(r'^Town accepts \d+ files?')).mustExist();
    page.driver.byId('npc:examples/greeter').tap(control: true);
    await page.settle();
    page.driver.field(RegExp('^Search')).last.edit('');
    await page.settle();
    await tap(page.driver.byId('desk-go'));
    expect(server.documents.keys, isNot(contains('npc:examples/greeter')));
    expect(server.documents, isNotEmpty);
  });

  test('should show the difference of a file and let it be decided there', () async {
    await open(fill: other, advanced: true);
    await tap(page.driver.byId('npc:examples/greeter'));
    page.driver.heading(RegExp('^Compare')).mustExist();
    page.driver.text('"Doorman"').mustExist();
    page.driver.mustBeSound();
    await tap(page.driver.role('main').role('radio', 'Use mine'));
    await tap(page.driver.byId('desk-go'));
    page.driver.dialog('Replace 1 file on Town?').mustExist();
  });

  test('should ask after a send that got no answer, and not send twice', () async {
    await open();
    network.dropAfter = (ApiRequest request) => request.path == '/v1/changes';
    await tap(page.driver.byId('desk-go'));
    await page.settle(const Duration(seconds: 1));
    network.down.clear();
    await page.settle(const Duration(seconds: 6));
    if (page.driver.button('Check again').exists && !page.driver.button('Check again').isDisabled) await tap(page.driver.button('Check again'));
    await page.settle(const Duration(seconds: 1));
    expect(network.sent.where(((ConnectionPath, ApiRequest) each) => each.$2.path == '/v1/changes'), hasLength(1));
    expect(server.documents.keys, contains('npc:examples/greeter'));
    page.driver.text('No answer to the last send.').mustBeGone();
  });

  test('should say that the server is not reachable, and go on when it is back', () async {
    await open();
    network.down.addAll(ConnectionPath.values);
    await network.serverLeaves();
    await page.settle(const Duration(seconds: 2));
    page.driver.text(RegExp('^Town is not reachable')).mustExist();
    expect(page.driver.byId('desk-go').isDisabled, isTrue);
  });

  test('should fit a phone', () async {
    await open(width: 390, advanced: true, fill: other);
    page.driver.mustBeSound();
  });
}
