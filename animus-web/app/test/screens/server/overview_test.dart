import 'dart:async';
import 'dart:convert';

import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/server_profiles.dart' show ServerToken;
import 'package:animus_editor/services/server/transport.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/edit_source.dart';
import '../../support/fake_transport.dart' hide settle;
import '../../support/live_page.dart';
import '../../support/page.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> tap(PageFind control) async {
    control.tap();
    await page.settle();
  }

  PageFind main() => page.driver.role('main');

  test('should name the workspace, and give it another name', () async {
    page = await TestPage.open();
    main().heading('Overview').mustExist();
    page.driver.byId('workspace-name').edit('Harbor');
    page.driver.byId('workspace-name').press('Enter');
    await page.settle();
    expect(page.editor.store.workspace?.name, 'Harbor');
    page.driver.mustBeSound();
  });

  test('should list the files with problems and lead to the first one of a file', () async {
    page = await TestPage.open();
    final Map<String, Object?> npc = Map<String, Object?>.of(page.json(DocumentKind.npc, 'examples/greeter')! as Map<String, Object?>)..['type'] = 'nothing here';
    page.driver.run(() => unawaited(page.editor.store.editSource(DocumentKind.npc, 'examples/greeter', jsonEncode(npc))));
    await page.settle();
    main().button(RegExp('^Files with problems')).mustExist();
    final PageFind row = main().button(RegExp('^Greeter'));
    expect(row.words, contains('problem'));
    await tap(row);
    expect(page.address, startsWith('/npc/examples%2Fgreeter'));
  });

  test('should offer a first file and an import where there is none', () async {
    page = await TestPage.open(address: '/');
    await tap(page.driver.button('Blank workspace'));
    page.driver.press('Escape');
    await page.settle();
    main().text('No files yet').mustExist();
    main().button('New NPC').mustExist();
    await tap(main().button('Import'));
    expect(page.address, endsWith('/import'));
  });

  test('should say that there is no such workspace, with the way back', () async {
    page = await TestPage.open(address: '/workspace/gone');
    page.driver.text('There is no workspace "gone" in this browser').mustExist();
    await tap(page.driver.button('All workspaces').last);
    expect(page.address, '/');
  });

  test('should ask for a pairing where the server of the address has none', () async {
    page = await TestPage.open(address: '/workspace/server-0123456789abcdef');
    page.driver.heading('Server not paired').mustExist();
    page.driver.field('Pairing link').mustExist();
  });

  test('should show how a paired server stands, what it allows and when the pairing ends', () async {
    final LivePage live = await LivePage.open();
    page = live.page;
    main().text('Online').mustExist();
    main().text('Allows').mustExist();
    main().text('See files').mustExist();
    main().text('Folders').mustBeGone();
    main().text('Pairing ends').mustExist();
    main().text(RegExp(r'^\d+ \w+ 2030 unless used')).mustExist();
    main().button('Pair again').mustExist();
    page.driver.mustBeSound();
  });

  test('should keep the path, the addresses and the key in Details', () async {
    final LivePage live = await LivePage.open(
      withProfile: pairedWith(label: 'Evening build', client: 'My laptop', folders: const <String>['town', 'market']),
    );
    page = live.page;
    main().text('town, market').mustExist();
    main().text(profile.fingerprint).mustBeGone();
    await tap(main().button('Details'));
    main().text('Direct').mustExist();
    for (final String fact in <String>[profile.directUrl!, profile.relayUrl!, profile.fingerprint, 'Evening build', 'My laptop']) {
      main().text(fact).mustExist();
    }
    page.driver.mustBeSound();
  });

  test('should disconnect and connect again', () async {
    final LivePage live = await LivePage.open();
    page = live.page;
    await tap(main().button('Disconnect'));
    main().text('Disconnected').mustExist();
    await tap(main().button('Connect'));
    await page.settle(const Duration(seconds: 1));
    main().text('Online').mustExist();
  });

  test('should say why a server is not reachable, and try it at once', () async {
    final LivePage live = await LivePage.open();
    page = live.page;
    live.network.down.addAll(ConnectionPath.values);
    await live.network.serverLeaves();
    live.network.down.addAll(ConnectionPath.values);
    for (final FakeTransport transport in live.network.transports.toList()) {
      await transport.close();
    }
    await page.settle(const Duration(seconds: 5));
    main().text('Not reachable').mustExist();
    main().text(RegExp(r'Next try at \d\d:\d\d:\d\d\.$')).mustExist();
    live.network.down.clear();
    live.network.serverReturns();
    await tap(main().button('Try now'));
    await page.settle(const Duration(seconds: 1));
    main().text('Online').mustExist();
  });

  test('should offer the same pairing again when it ended', () async {
    final ServerToken limited = ServerToken(token: token.token, tokenId: token.tokenId, scopes: const <String>['read', 'apply:npcs'], folders: const <String>['town'], expiresAt: token.expiresAt);
    final LivePage live = await LivePage.open(withProfile: pairedWith(scopes: limited.scopes, folders: limited.folders), withToken: limited);
    page = live.page;
    live.network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(401, <String, Object?>{'error': <String, Object?>{'code': 'token-revoked', 'message': 'revoked'}}));
    live.network.refuseStreamWith = const StreamRefused(401, 'token-revoked');
    await live.network.lastStream.end('token-revoked');
    await page.settle(const Duration(seconds: 2));
    main().text('Pairing ended').mustExist();
    main().text('Pairing ends').mustBeGone();
    // The strip and the row say it; a third line would only repeat them.
    page.driver.text(RegExp('revoked')).mustBeGone();
    page.driver.mustBeSound();
    await tap(main().button('Pair again'));
    page.driver.heading('Pair Town').mustExist();
    page.driver.text('/animus editor pair scopes=read,apply:npcs folders=town').mustExist();
  });

  test('should fit a phone', () async {
    final LivePage live = await LivePage.open(advanced: true, width: 390);
    page = live.page;
    await tap(main().button('Details'));
    page.driver.mustBeSound();
  });
}
