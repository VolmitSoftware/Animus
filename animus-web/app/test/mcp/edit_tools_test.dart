import 'dart:async';

import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:mcp_link/mcp_link.dart';
import 'package:test/test.dart';

import '../support/live_page.dart';
import '../support/page.dart';
import '../support/test_link.dart';

const String _greeter = 'npcs/examples/greeter.json';

List<Json> _items(Json answer, String key) => <Json>[for (final Object? each in answer[key]! as List<Object?>) each! as Json];

void main() {
  late TestPage page;

  setUp(() async {
    page = await TestPage.open(at: '/npc/examples%2Fgreeter');
    await page.allow(Access.edit);
  });

  tearDown(() => page.close());

  Object? greeter(String key) => (page.json(DocumentKind.npc, 'examples/greeter')! as Json)[key];

  Future<Json> edit(List<Json> changes, {bool dryRun = false}) async => page.call('edit', <String, Object?>{'revision': await page.revision(), 'changes': changes, if (dryRun) 'dryRun': true});

  Future<String> refused(List<Json> changes) async => page.refusal('edit', <String, Object?>{'revision': await page.revision(), 'changes': changes});

  /// The person gives the open NPC another name.
  Future<void> typed(String name) async {
    page.driver.run(() => unawaited(page.editor.store.commit(documents: <DocumentChange>[DocumentChange.update(DocumentKind.npc, 'examples/greeter', (Object? json) => <String, Object?>{...json! as Json, 'name': name})])));
    await page.settle();
  }

  group('an edit', () {
    test('should change several files in one step that the person can undo', () async {
      final Json answer = await edit(<Json>[
        <String, Object?>{'path': _greeter, 'op': 'replace', 'at': '/name', 'value': 'Host'},
        <String, Object?>{'path': _greeter, 'op': 'add', 'at': '/lines', 'value': <Object?>['Hello']},
        <String, Object?>{'path': 'shops/shop/bakery.json', 'op': 'replace', 'at': '/title', 'value': 'Mill'},
      ]);
      expect(greeter('name'), 'Host');
      expect(greeter('lines'), <Object?>['Hello']);
      expect(<Object?>[for (final Json each in _items(answer, 'files')) each['path']], <String>[_greeter, 'shops/shop/bakery.json']);
      expect(page.driver.text('A program changed 2 files').exists, isTrue);
      page.driver.button('Undo').first.tap();
      await page.settle();
      expect(greeter('name'), 'Greeter');
      expect((page.json(DocumentKind.shop, 'shop:bakery')! as Json)['title'], isNot('Mill'));
    });

    test('should change nothing when it only tries', () async {
      final String before = await page.revision();
      final Json answer = await edit(<Json>[<String, Object?>{'path': _greeter, 'op': 'remove', 'at': '/behaviors/0'}], dryRun: true);
      expect(answer, allOf(containsPair('dryRun', true), containsPair('revision', before)));
      expect(greeter('behaviors'), <Object?>['greeter:greeter']);
      await page.allow(Access.read);
      await edit(<Json>[<String, Object?>{'path': _greeter, 'op': 'remove', 'at': '/behaviors/0'}], dryRun: true);
      expect(await refused(<Json>[<String, Object?>{'path': _greeter, 'op': 'remove', 'at': '/behaviors/0'}]), 'Read-only session. Edit draft is disabled.');
    });

    test('should refuse a new error and name its place', () async {
      expect(
        await refused(<Json>[<String, Object?>{'path': _greeter, 'op': 'replace', 'at': '/position/x', 'value': 'far'}]),
        allOf(startsWith('Not changed. npcs/examples/greeter.json /position/x: X'), endsWith('.')),
      );
      expect(greeter('name'), 'Greeter');
    });

    test('should leave an error alone that was there before', () async {
      final Json answer = await edit(<Json>[<String, Object?>{'path': 'npcs/examples/broken.json', 'op': 'replace', 'at': '/name', 'value': 'Fixed'}]);
      expect(_items(answer, 'files').single, containsPair('errors', 1));
      await edit(<Json>[<String, Object?>{'path': 'npcs/examples/broken.json', 'op': 'add', 'at': '/uuid', 'value': '00000000-0000-4000-8000-000000000009'}]);
      expect((await page.call('project'))['withProblems'], 0);
    });

    test('should tell of a name that leads nowhere, and still change the file', () async {
      const String quest = 'quests/town/bread.json';
      await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': quest, 'name': 'Bread'});
      final Json answer = await edit(<Json>[<String, Object?>{'path': quest, 'op': 'add', 'at': '/givers', 'value': <Object?>['miller']}]);
      final Json file = _items(answer, 'files').single;
      expect(file, containsPair('errors', 0));
      expect(_items(file, 'problems').single, allOf(containsPair('severity', 'warning'), containsPair('at', '/givers/0')));
    });

    test('should make a file with write', () async {
      const String path = 'gui/holograms/town/gate.json';
      final Json answer = await edit(<Json>[
        <String, Object?>{
          'path': path,
          'op': 'write',
          'value': <String, Object?>{
            'schemaVersion': 3,
            'revision': 1,
            'anchor': <String, Object?>{'world': 'world', 'position': <Object?>[0, 64, 0]},
            'lines': <Object?>['Gate'],
          },
        },
        <String, Object?>{'path': path, 'op': 'add', 'at': '/lines/-', 'value': 'Closed'},
      ]);
      expect(_items(answer, 'files').single, containsPair('created', true));
      expect((page.json(DocumentKind.hologram, 'town:gate')! as Json)['lines'], <Object?>['Gate', 'Closed']);
    });

    test('should refuse what is no change of a file', () async {
      expect(await refused(<Json>[<String, Object?>{'path': 'config.toml', 'op': 'write', 'value': 1}]), 'config.toml is no path of a file. animus_list shows how paths look.');
      expect(await refused(<Json>[<String, Object?>{'path': 'npcs/town/nobody.json', 'op': 'add', 'at': '/name', 'value': 'A'}]), startsWith('No file npcs/town/nobody.json.'));
      expect(await refused(<Json>[<String, Object?>{'path': _greeter, 'op': 'replace', 'at': '/name'}]), 'replace of $_greeter /name needs a value.');
      expect(await refused(<Json>[<String, Object?>{'path': _greeter, 'op': 'remove'}]), 'remove of $_greeter needs at.');
      expect(await refused(<Json>[<String, Object?>{'path': 'recordings/dance.json', 'op': 'write', 'value': <String, Object?>{}}]), 'Recordings cannot be made here.');
      expect(await refused(<Json>[<String, Object?>{'path': 'behaviors/shop/keeper.json', 'op': 'write', 'value': <String, Object?>{}}]), 'shop:keeper is packs/shop/behaviors/shop/keeper.json.');
    });

    test('should answer with no files when nothing is different', () async {
      final String before = await page.revision();
      final Json answer = await edit(<Json>[<String, Object?>{'path': _greeter, 'op': 'replace', 'at': '/name', 'value': 'Greeter'}]);
      expect(answer['files'], isEmpty);
      expect(answer['revision'], before);
      expect(page.editor.store.canUndo, isFalse);
    });

    test('should wait for the person', () async {
      page.host.link.typing = true;
      expect(await refused(<Json>[<String, Object?>{'path': _greeter, 'op': 'replace', 'at': '/name', 'value': 'Host'}]), 'Finish the current editor action first.');
      page.host.link.typing = false;
      page.driver.run(() => page.editor.store.setCodeDraft(DocumentKind.npc, 'examples/greeter', '{'));
      expect(await refused(<Json>[<String, Object?>{'path': _greeter, 'op': 'replace', 'at': '/name', 'value': 'Host'}]), startsWith('Somebody has typed code of $_greeter'));
      expect(await page.refusal('delete', <String, Object?>{'revision': await page.revision(), 'path': _greeter}), startsWith('Somebody has typed code'));
    });

    test('should refuse the revision of an older state', () async {
      final String before = await page.revision();
      await typed('Host');
      expect(
        await page.refusal('edit', <String, Object?>{
          'revision': before,
          'changes': <Json>[<String, Object?>{'path': _greeter, 'op': 'replace', 'at': '/name', 'value': 'Guest'}],
        }),
        'Stale revision. Read the project again.',
      );
      expect(greeter('name'), 'Host');
    });
  });

  group('undo and redo', () {
    test('should walk through the edits of programs', () async {
      await page.change(_greeter, 'replace', '/name', value: 'One');
      Json last = await page.change(_greeter, 'replace', '/name', value: 'Two');
      last = await page.call('undo', <String, Object?>{'revision': last['revision']});
      expect(greeter('name'), 'One');
      expect(last['files'], <String>[_greeter]);
      last = await page.call('undo', <String, Object?>{'revision': last['revision']});
      expect(greeter('name'), 'Greeter');
      expect(await page.refusal('undo', <String, Object?>{'revision': last['revision']}), 'No matching edit for this revision.');
      last = await page.call('redo', <String, Object?>{'revision': last['revision']});
      last = await page.call('redo', <String, Object?>{'revision': last['revision']});
      expect(greeter('name'), 'Two');
    });

    test('should leave the edits of the person alone', () async {
      await page.change(_greeter, 'replace', '/name', value: 'One');
      await typed('Mine');
      expect(await page.refusal('undo', <String, Object?>{'revision': await page.revision()}), 'No matching edit for this revision.');
      await page.change(_greeter, 'replace', '/name', value: 'Two');
      final Json back = await page.call('undo', <String, Object?>{'revision': await page.revision()});
      expect(greeter('name'), 'Mine');
      expect(await page.refusal('undo', <String, Object?>{'revision': back['revision']}), 'No matching edit for this revision.');
    });
  });

  group('a new file', () {
    test('should come from the starting point of its kind', () async {
      final Json answer = await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': 'npcs/town/miller.json', 'name': 'Miller'});
      expect(_items(answer, 'files').single, allOf(containsPair('created', true), containsPair('errors', 0)));
      expect((page.json(DocumentKind.npc, 'town/miller')! as Json)['name'], 'Miller');
      expect(page.driver.text('A program created Miller').exists, isTrue);
      await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': 'behaviors/town/rounds.json', 'template': 'patrol'});
      expect((page.json(DocumentKind.behavior, 'town:rounds')! as Json)['id'], 'town:rounds');
    });

    test('should be a copy under its own id', () async {
      await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': 'npcs/town/host.json', 'from': _greeter, 'name': 'Host'});
      final Json copy = page.json(DocumentKind.npc, 'town/host')! as Json;
      expect(copy, allOf(containsPair('name', 'Host'), containsPair('id', 'host'), containsPair('behaviors', <Object?>['greeter:greeter'])));
      expect(copy['uuid'], isNot(greeter('uuid')));
    });

    test('should only be told when it is tried', () async {
      final Json answer = await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': 'shops/town/mill.json', 'dryRun': true});
      expect(_items(answer, 'files').single, containsPair('path', 'shops/town/mill.json'));
      expect(page.json(DocumentKind.shop, 'town:mill'), isNull);
    });

    test('should be refused with the reason', () async {
      Future<String> why(Json arguments) async => page.refusal('create', <String, Object?>{'revision': await page.revision(), ...arguments});
      expect(await why(<String, Object?>{'path': _greeter, 'name': 'Host'}), 'examples/greeter is taken.');
      expect(await why(<String, Object?>{'path': 'npcs/town/miller.json'}), 'Give the NPC a name.');
      expect(await why(<String, Object?>{'path': 'behaviors/town/rounds.json', 'template': 'dance'}), 'No template dance for Behaviors. animus_catalog lists them.');
      expect(await why(<String, Object?>{'path': 'animations/town/golem/walk.json'}), 'An animation goes below its rig, and town:golem is no rig of this workspace.');
      expect(await why(<String, Object?>{'path': 'shops/town/mill.json', 'from': _greeter}), '$_greeter cannot be copied to shops/town/mill.json.');
      expect(await why(<String, Object?>{'path': 'packs/shop/behaviors/shop/other.json'}), 'A new file with this id goes to behaviors/shop/other.json.');
    });

    test('should have its animation below its rig', () async {
      await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': 'rigs/town/golem.json'});
      final Json answer = await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': 'animations/town/golem/walk.json', 'template': 'wave'});
      expect(<Object?>[for (final Json each in _items(answer, 'files')) each['path']], unorderedEquals(<String>['animations/town/golem/walk.json', 'rigs/town/golem.json']));
    });
  });

  group('a rename', () {
    test('should take the places along that name the file, and tell the others', () async {
      final Json tried = await page.call('rename', <String, Object?>{'revision': await page.revision(), 'path': 'behaviors/greeter/greeter.json', 'to': 'behaviors/town/hello.json', 'dryRun': true});
      expect(page.json(DocumentKind.behavior, 'town:hello'), isNull);
      expect(_items(tried, 'files'), hasLength(greaterThan(2)));
      await page.call('rename', <String, Object?>{'revision': await page.revision(), 'path': 'behaviors/greeter/greeter.json', 'to': 'behaviors/town/hello.json'});
      expect(greeter('behaviors'), <Object?>['town:hello']);
      final Json shop = await page.call('rename', <String, Object?>{'revision': await page.revision(), 'path': 'shops/shop/bakery.json', 'to': 'shops/shop/mill.json'});
      expect(<Object?>[for (final Json each in _items(shop, 'stillNamed')) each['path']], contains('npcs/examples/shopkeeper.json'));
    });

    test('should keep the open file open', () async {
      await page.call('rename', <String, Object?>{'revision': await page.revision(), 'path': _greeter, 'to': 'npcs/town/host.json'});
      expect(await page.call('project'), containsPair('open', 'npcs/town/host.json'));
      expect(page.driver.text('A program renamed Greeter').exists, isTrue);
    });

    test('should be refused with the reason', () async {
      Future<String> why(String path, String to) async => page.refusal('rename', <String, Object?>{'revision': await page.revision(), 'path': path, 'to': to});
      expect(await why(_greeter, 'shops/town/host.json'), '$_greeter cannot go to shops/town/host.json.');
      expect(await why(_greeter, 'npcs/examples/broken.json'), 'examples/broken is taken.');
      expect(await why('packs/shop/behaviors/shop/keeper.json', 'behaviors/shop/seller.json'), 'With this id the file goes to packs/shop/behaviors/shop/seller.json.');
    });
  });

  test('a delete should name what still names the file', () async {
    final Json answer = await page.call('delete', <String, Object?>{'revision': await page.revision(), 'path': 'shops/shop/bakery.json'});
    expect(page.json(DocumentKind.shop, 'shop:bakery'), isNull);
    expect(_items(answer, 'files').single, <String, Object?>{'path': 'shops/shop/bakery.json', 'deleted': true});
    expect(<Object?>[for (final Json each in _items(answer, 'stillNamed')) each['path']], unorderedEquals(<String>['npcs/examples/shopkeeper.json', 'gui/inventories/shop/counter.json']));
    await page.call('undo', <String, Object?>{'revision': answer['revision']});
    expect(page.json(DocumentKind.shop, 'shop:bakery'), isNotNull);
  });

  group('on a server', () {
    late LivePage live;

    setUp(() async {
      live = await LivePage.open();
      await live.page.allow(Access.edit);
    });

    tearDown(() => live.close());

    /// The server has [name] now, and says so.
    Future<void> news(String id, String name) async {
      live.server.put(DocumentKind.npc, 'town/$id', npcJson(id, name));
      live.page.driver.run(() => live.network.lastStream.emit(<String, Object?>{
            'type': 'catalog',
            'documents': <Object?>[live.server.version(live.server.documents['npc:town/$id']!)],
          }));
      await live.page.settle();
    }

    test('should keep the revision when further files arrive, and lose it when a file changes', () async {
      final String before = await live.page.revision();
      await news('smith', 'Smith');
      expect(live.page.json(DocumentKind.npc, 'town/smith'), isNotNull);
      expect(await live.page.revision(), before);
      await news('guard', 'Watchman');
      expect((live.page.json(DocumentKind.npc, 'town/guard')! as Json)['name'], 'Watchman');
      expect(await live.page.revision(), isNot(before));
    });
  });
}
