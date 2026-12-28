import 'dart:convert';

import 'package:animus_editor/logic/page/pair_text.dart';
import 'package:animus_editor/services/server/scope_words.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../../tool/fake_server/identity.dart';
import '../../live_session_test.dart' show MiniServer;
import '../../support/fake_transport.dart';
import '../../support/memory_host.dart';
import '../../support/page.dart';

/// The code of a link, as the plugin prints it.
String pairingCode({
  String expiresAt = '2030-11-04T12:10:00Z',
  String? label = 'Harbor SMP',
  String? directUrl = 'https://play.example.net:9797',
  String? relayUrl,
  List<String> scopes = const <String>['read', 'validate', 'apply:npcs'],
  List<String>? folders,
}) =>
    'ANM1.${base64Url.encode(utf8.encode(jsonEncode(<String, Object?>{
      'v': 1,
      'directUrl': ?directUrl,
      'relayUrl': ?relayUrl,
      'fingerprint': fakeFingerprint,
      'serverKey': fakeServerKey,
      'tokenId': 'tok_0001AbCd',
      'secret': 'ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM',
      'expiresAt': expiresAt,
      'scopes': scopes,
      'folders': ?folders,
      'label': ?label,
    }))).replaceAll('=', '')}';

void main() {
  late TestPage page;
  late FakeNetwork network;
  late MiniServer server;

  /// How the server answers `/v1/pair`; null gives a token.
  ApiResponse? refusal;
  final List<Map<String, Object?>> asked = <Map<String, Object?>>[];

  setUp(() {
    refusal = null;
    asked.clear();
    server = MiniServer();
    network = FakeNetwork(serverHandler(rest: (ApiRequest request) {
      if (request.path != '/v1/pair') return server.handle(request);
      asked.add(request.body! as Map<String, Object?>);
      return refusal ?? pairAnswer(tokenId: 'tok_0001AbCd', scopes: const <String>['read', 'validate', 'apply:npcs']);
    }));
  });

  tearDown(() => page.close());

  Future<void> open(String address, {double width = 1440, ServerProfile? known}) async => page = await TestPage.open(
        address: address,
        width: width,
        hostOf: (String address, WorkspaceRecords records) {
          final MemoryHost host = MemoryHost(address: address, records: records, folder: siteFolder, transports: (ConnectionPath path, String url, String fingerprint) => network.open(path, url));
          if (known != null) ServerProfileStore(local: host.settings, session: host.visit).save(<ServerProfile>[known]);
          return host;
        },
      );

  Future<void> tap(PageFind control) async {
    control.tap();
    await page.settle();
  }

  /// The pairing link field as the page stands with it.
  PageFind field() => page.driver.field('Pairing link');

  test('should take the code out of the address, pair and open the server', () async {
    await open('/pair/${pairingCode()}');
    expect(page.address, '/pair');
    expect('${page.host.history.location}', isNot(contains('ANM1')));
    page.driver.heading('Pair Harbor SMP').mustExist();
    page.driver.text(RegExp(r'^Works until \d\d:\d\d, once$')).mustExist();
    expect(page.driver.focused.name, 'Pair');
    page.driver.mustBeSound();
    await tap(page.driver.button('Pair'));
    expect(asked.single['client'], 'Chrome on macOS');
    expect(page.address, startsWith('/workspace/server-'));
    page.driver.text(RegExp('^Paired with ')).mustExist();
    // Back does not lead to a link that is spent.
    await page.back();
    expect(page.address, isNot(startsWith('/pair')));
  });

  test('should say what the link allows, and the folders only when it is limited to some', () async {
    await open('/pair/${pairingCode()}');
    page.driver.text('See files, Check changes, Edit NPCs').mustExist();
    page.driver.text('Folders').mustBeGone();
    await page.close();
    await open('/pair/${pairingCode(folders: const <String>['town', 'market/north'])}');
    page.driver.text('Folders').mustExist();
    page.driver.text('town, market/north').mustExist();
  });

  test('should keep a pairing for this tab only on a computer that others use', () async {
    await open('/pair/${pairingCode()}');
    expect(page.driver.isOn('Remember this browser'), isTrue);
    page.driver.flip('Remember this browser');
    await page.settle();
    await tap(page.driver.button('Pair'));
    final String id = page.editor.hub.servers.single.id;
    expect(page.host.settings.read('animus.token.$id'), isNull);
    expect(page.host.visit.read('animus.token.$id'), isNotNull);
  });

  test('should keep where the link leads and the name of the browser in Details', () async {
    await open('/pair/${pairingCode(relayUrl: 'wss://relay.example.net')}');
    page.driver.text(fakeFingerprint).mustBeGone();
    page.driver.field('Browser name').mustBeGone();
    await tap(page.driver.button('Details'));
    page.driver.text(fakeFingerprint).mustExist();
    page.driver.text('https://play.example.net:9797').mustExist();
    page.driver.text('wss://relay.example.net').mustExist();
    page.driver.text('Harbor SMP').mustExist();
    page.driver.field('Browser name').edit('My laptop');
    await tap(page.driver.button('Pair'));
    expect(asked.single['client'], 'My laptop');
  });

  test('should go on as soon as a link is pasted, and say at once when it is none', () async {
    await open('/pair');
    page.driver.heading('Pair a server').mustExist();
    page.driver.text(pairCommand()).mustExist();
    expect(page.driver.focused.name, 'Pairing link');
    page.driver.button('Open link').mustBeGone();
    field().edit('https://animus.example/');
    page.driver.text(notALink.title).mustExist();
    field().edit('');
    page.driver.text(notALink.title).mustBeGone();
    field().edit('https://animus.example/#/pair/${pairingCode()}');
    await page.settle();
    page.driver.heading('Pair Harbor SMP').mustExist();
    field().mustBeGone();
    expect(page.driver.focused.name, 'Pair');
    expect(network.sent, isEmpty);
  });

  test('should ask for a link where the address has none that can be read', () async {
    await open('/pair/ANM1.nothing');
    page.driver.text(notALink.title).mustExist();
    page.driver.text(pairCommand()).mustExist();
    field().edit(pairingCode());
    await page.settle();
    page.driver.text(notALink.title).mustBeGone();
    await tap(page.driver.button('Pair'));
    expect(page.address, startsWith('/workspace/server-'));
  });

  test('should leave it to the server whether a link is too old, as the clock here may be wrong', () async {
    await open('/pair/${pairingCode(expiresAt: '2020-01-01T00:00:00Z')}');
    await tap(page.driver.button('Pair'));
    expect(asked, hasLength(1));
    expect(page.address, startsWith('/workspace/server-'));
  });

  for (final (String code, int status, String title) in <(String, int, String)>[
    ('pairing-used', 409, 'This link was already used.'),
    ('pairing-expired', 410, 'This link expired.'),
    ('pairing-invalid', 404, 'The server does not know this link.'),
    ('pairing-revoked', 410, 'This link was revoked.'),
  ]) {
    test('should ask for a new link like it when the server answers $code', () async {
      refusal = ApiResponse(status, <String, Object?>{
        'error': <String, Object?>{'code': code, 'message': 'no'},
      });
      await open('/pair/${pairingCode(folders: const <String>['town'])}');
      await tap(page.driver.button('Pair'));
      page.driver.text(title).mustExist();
      page.driver.text('/animus editor pair scopes=read,validate,apply:npcs folders=town').mustExist();
      page.driver.button('Pair').mustBeGone();
      page.driver.button('Cancel').mustExist();
      expect(page.driver.focused.name, 'Pairing link');
      refusal = null;
      field().edit(pairingCode());
      await page.settle();
      page.driver.text(title).mustBeGone();
      await tap(page.driver.button('Pair'));
      expect(page.address, startsWith('/workspace/server-'));
    });
  }

  test('should name what to add where the server refuses the address of the editor', () async {
    refusal = const ApiResponse(403, <String, Object?>{
      'error': <String, Object?>{'code': 'origin-not-allowed', 'message': 'no'},
    });
    await open('/pair/${pairingCode()}');
    await tap(page.driver.button('Pair'));
    page.driver.text('The server does not accept this editor\'s address.').mustExist();
    page.driver.button('Pair').mustExist();
    await tap(page.driver.button(RegExp('^Copy ')));
    expect(page.driver.window.clipboard, '"https://animus.example"');
    page.driver.mustBeSound();
  });

  test('should count down while the server takes no other attempt', () async {
    refusal = const ApiResponse(429, <String, Object?>{
      'error': <String, Object?>{'code': 'rate-limited', 'message': 'no', 'retryAfterMillis': 3000},
    });
    await open('/pair/${pairingCode()}');
    page.driver.button('Pair').tap();
    await page.settle(const Duration(milliseconds: 80));
    page.driver.text('Too many pairing attempts.').mustExist();
    page.driver.text('Try again in 3 s.').mustExist();
    expect(page.driver.button('Pair').isDisabled, isTrue);
    await page.settle(const Duration(milliseconds: 1040));
    page.driver.text('Try again in 2 s.').mustExist();
    refusal = null;
    await page.settle(const Duration(seconds: 3));
    page.driver.text('Too many pairing attempts.').mustBeGone();
    await tap(page.driver.button('Pair'));
    expect(page.address, startsWith('/workspace/server-'));
  });

  test('should say that the server did not answer, and pair on the next press', () async {
    network.down.addAll(ConnectionPath.values);
    await open('/pair/${pairingCode()}');
    await tap(page.driver.button('Pair'));
    page.driver.text('The server did not answer.').mustExist();
    network.down.clear();
    await tap(page.driver.button('Pair'));
    expect(page.address, startsWith('/workspace/server-'));
  });

  test('should refuse another server that answers for the one of the link', () async {
    network.handler = serverHandler(fingerprint: 'sha256:${'1' * 64}');
    await open('/pair/${pairingCode()}');
    await tap(page.driver.button('Pair'));
    page.driver.text('A different server answered.').mustExist();
    expect(asked, isEmpty);
  });

  test('should pair a server again with what it was allowed, and leave with Escape', () async {
    final ServerProfile town = pairedWith(scopes: const <String>['read', 'apply:npcs'], folders: const <String>['town']);
    await open('/pair?server=${town.id}', known: town);
    page.driver.heading('Pair Town').mustExist();
    page.driver.text('/animus editor pair scopes=read,apply:npcs folders=town').mustExist();
    page.driver.press('Escape');
    await page.settle();
    expect(page.address, startsWith('/workspace/server-'));
  });

  test('should fit a phone', () async {
    await open('/pair/${pairingCode(label: 'A survival server with a long name for a phone screen', folders: const <String>['town/market/north/harbor', 'a_long_folder_name_without_any_break_in_it'])}', width: 390);
    await tap(page.driver.button('Details'));
    page.driver.mustBeSound();
  });
}
