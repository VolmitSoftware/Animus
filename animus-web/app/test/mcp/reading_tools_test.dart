import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/model/document_kind.dart';
import 'package:mcp_link/mcp_link.dart';
import 'package:test/test.dart';

import '../fixtures.dart';
import '../live_session_test.dart' show MiniServer;
import '../support/live_page.dart';
import '../support/page.dart';
import '../support/test_link.dart';

List<Json> _items(Json answer, [String key = 'items']) => <Json>[for (final Object? each in answer[key]! as List<Object?>) each! as Json];

List<Object?> _paths(Json answer, [String key = 'items']) => <Object?>[for (final Json each in _items(answer, key)) each['path']];

Uint8List _text(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  group('a workspace of this browser', () {
    late TestPage page;

    setUp(() async {
      page = await TestPage.open(at: '/npc/examples%2Fgreeter');
      await page.allow(Access.read);
    });

    tearDown(() => page.close());

    test('should tell what is open and what may be done', () async {
      final Json project = await page.call('project');
      expect(project, containsPair('workspace', 'Town'));
      expect(project, containsPair('access', 'read'));
      expect(project, containsPair('open', 'npcs/examples/greeter.json'));
      expect(project['files'], containsPair('npc', 3));
      expect(project, containsPair('withProblems', 1));
      expect(project, isNot(contains('server')));
    });

    test('should list by kind, by folder and in pages', () async {
      expect(_paths(await page.call('list', <String, Object?>{'kind': 'shop'})), <String>['shops/shop/bakery.json']);
      expect(_paths(await page.call('list', <String, Object?>{'folder': 'gui/'})), hasLength(3));
      final Json first = await page.call('list', <String, Object?>{'limit': 4});
      expect(_items(first), hasLength(4));
      expect(first, allOf(containsPair('next', 4), containsPair('total', 10)));
      expect(_items(await page.call('list', <String, Object?>{'offset': 8})), hasLength(2));
    });

    test('should find text in values, keys and names', () async {
      final List<Json> found = _items(await page.call('search', <String, Object?>{'query': 'FRESH BREAD EVERY'}));
      expect(found.single['path'], 'gui/holograms/shop/sign.json');
      expect(_items(found.single, 'matches').single['at'], '/lines/1');
      final Json keys = await page.call('search', <String, Object?>{'query': 'schemaVersion', 'kind': 'npc'});
      expect(_items(_items(keys).first, 'matches').single['at'], '/schemaVersion');
      expect(_paths(await page.call('search', <String, Object?>{'query': 'counter'})), contains('gui/inventories/shop/counter.json'));
    });

    test('should read a file, a part of it and a list in pages', () async {
      final Json whole = await page.call('read', <String, Object?>{'path': 'npcs/examples/greeter.json'});
      expect((whole['value']! as Json)['name'], 'Greeter');
      final Json part = await page.call('read', <String, Object?>{'path': 'npcs/examples/greeter.json', 'at': '/position/x'});
      expect(part['value'], -7.5);
      final Json rows = await page.call('read', <String, Object?>{'path': 'behaviors/greeter/greeter.json', 'at': '/triggers', 'limit': 1});
      expect(rows['items'], hasLength(1));
      expect(rows['next'], 1);
    });

    test('should say which file or place is not there', () async {
      expect(await page.refusal('read', <String, Object?>{'path': 'npcs/examples/nobody.json'}), 'No file npcs/examples/nobody.json. animus_list has all paths.');
      expect(await page.refusal('read', <String, Object?>{'path': 'behaviors/shop/keeper.json'}), 'No file behaviors/shop/keeper.json. shop:keeper is packs/shop/behaviors/shop/keeper.json.');
      expect(await page.refusal('read', <String, Object?>{'path': 'npcs/examples/greeter.json', 'at': '/hat'}), 'Missing field hat.');
    });

    test('should tell the problems that the person sees', () async {
      final Json all = await page.call('validate');
      expect(_paths(all), <String>['npcs/examples/broken.json']);
      expect(_items(_items(all).single, 'problems').single, <String, Object?>{'severity': 'error', 'at': '/uuid', 'problem': 'UUID is required'});
      final Json one = await page.call('validate', <String, Object?>{'path': 'npcs/examples/greeter.json'});
      expect(one, allOf(containsPair('errors', 0), containsPair('problems', isEmpty)));
    });

    test('should tell of code that is typed and not used', () async {
      page.driver.run(() => page.editor.store.setCodeDraft(DocumentKind.npc, 'examples/greeter', '{'));
      expect((await page.call('validate'))['codeNotUsed'], <String>['examples/greeter']);
    });

    test('should tell both ways of a reference', () async {
      final Json answer = await page.call('references', <String, Object?>{'path': 'shops/shop/bakery.json'});
      expect(answer['uses'], isEmpty);
      expect(_paths(answer, 'usedBy'), unorderedEquals(<String>['npcs/examples/shopkeeper.json', 'gui/inventories/shop/counter.json']));
    });
  });

  test('should show the parts of a file that is too long', () async {
    final TestPage page = await TestPage.open(files: fixtureFiles('export')
      ..['recordings/walk.json'] = _text(jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'frames': <Object?>[for (int at = 0; at < 20000; at++) at],
      })));
    await page.allow(Access.read);
    final Json whole = await page.call('read', <String, Object?>{'path': 'recordings/walk.json'});
    expect(whole, isNot(contains('value')));
    expect(_items(whole, 'parts').last, allOf(containsPair('at', '/frames'), containsPair('items', 20000)));
    final Json frames = await page.call('read', <String, Object?>{'path': 'recordings/walk.json', 'at': '/frames'});
    expect(frames['items'], hasLength(100));
    await page.close();
  });

  test('should give the text of a file that is no JSON', () async {
    final TestPage page = await TestPage.open(files: fixtureFiles('export')..['npcs/examples/torn.json'] = _text('{"name": '));
    await page.allow(Access.read);
    final Json torn = await page.call('read', <String, Object?>{'path': 'npcs/examples/torn.json'});
    expect(torn['text'], '{"name": ');
    await page.close();
  });

  group('the workspace of a server', () {
    test('should tell its state and what waits', () async {
      final LivePage live = await LivePage.open();
      await live.page.allow(Access.edit);
      expect((await live.page.call('project'))['server'], <String, Object?>{'name': 'Town', 'state': 'Online', 'online': true, 'waitsForApply': 0});
      await live.page.change('npcs/town/guard.json', 'replace', '/name', value: 'Night guard');
      final Json guard = _items(await live.page.call('list', <String, Object?>{'folder': 'npcs/town/guard'})).single;
      expect(guard, containsPair('waits', 'modified'));
      await live.close();
    });

    test('should say which files the server did not send', () async {
      final LivePage live = await LivePage.open(fill: (MiniServer server) => server
        ..put(DocumentKind.npc, 'town/guard', npcJson('guard', 'Guard'))
        ..put(DocumentKind.npc, 'town/baker', npcJson('baker', 'Baker'))
        ..refused['npc:town/baker'] = 'unavailable');
      await live.page.allow(Access.edit);
      expect(await live.page.call('project'), containsPair('unread', 1));
      expect(await live.page.call('search', <String, Object?>{'query': 'guard'}), containsPair('unread', 1));
      expect(await live.page.refusal('read', <String, Object?>{'path': 'npcs/town/baker.json'}), startsWith('npcs/town/baker.json is not read from the server.'));
      expect(
        await live.page.refusal('edit', <String, Object?>{
          'revision': await live.page.revision(),
          'changes': <Json>[<String, Object?>{'path': 'npcs/town/baker.json', 'op': 'write', 'value': npcJson('baker', 'Miller')}],
        }),
        startsWith('npcs/town/baker.json is not read from the server.'),
      );
      await live.close();
    });
  });
}
