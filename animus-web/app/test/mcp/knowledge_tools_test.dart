import 'package:animus_editor/mcp/surface.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:mcp_link/mcp_link.dart';
import 'package:test/test.dart';

import '../support/page.dart';
import '../support/test_link.dart';

List<Json> _items(Json answer, [String key = 'items']) => <Json>[for (final Object? each in answer[key]! as List<Object?>) each! as Json];

Json _field(Json answer, String key) => _items(answer, 'fields').firstWhere((Json each) => each['key'] == key);

void main() {
  late TestPage page;

  setUp(() async {
    page = await TestPage.open();
    await page.allow(Access.read);
  });

  tearDown(() => page.close());

  group('a schema', () {
    test('should tell the fields of a file with their limits', () async {
      final Json npc = await page.call('schema', <String, Object?>{'kind': 'npc'});
      expect(_field(npc, 'name'), allOf(containsPair('required', true), containsPair('maxLength', 256)));
      expect(_field(npc, 'position'), containsPair('type', 'object'));
    });

    test('should go inside, also where a list has no items yet', () async {
      final Json module = await page.call('schema', <String, Object?>{'kind': 'npc', 'at': '/modules/animus:navigation'});
      expect(_field(module, 'speed'), allOf(containsPair('least', 1), containsPair('most', 5)));
      final Json step = await page.call('schema', <String, Object?>{'kind': 'behavior', 'at': '/triggers/0'});
      expect(_items(step, 'fields'), isNotEmpty);
    });

    test('should follow the values of a file', () async {
      final Json step = await page.call('schema', <String, Object?>{'kind': 'behavior', 'path': 'behaviors/greeter/greeter.json', 'at': '/routines/main/steps/0'});
      expect(<Object?>[for (final Json each in _items(step, 'fields')) each['key']], containsAll(<String>['type', 'capability', 'arguments']));
    });

    test('should tell the arguments of an action', () async {
      final Json say = await page.call('schema', <String, Object?>{'kind': 'behavior', 'name': 'animus:say'});
      expect(say, containsPair('is', 'action'));
      expect(_field(say, 'text'), containsPair('required', true));
      final Json click = await page.call('schema', <String, Object?>{'kind': 'behavior', 'name': 'interaction'});
      expect(click['context'], contains('sneaking'));
    });

    test('should answer for every kind, or say why not', () async {
      for (final String kind in kindNames) {
        if (page.editor.names.schemas.forKind(DocumentKind.parse(kind)!) == null) {
          expect(await page.refusal('schema', <String, Object?>{'kind': kind}), endsWith('have no schema. Read one with animus_read to see its fields.'));
        } else {
          expect((await page.call('schema', <String, Object?>{'kind': kind}))['fields'], isNotEmpty, reason: kind);
        }
      }
    });

    test('should say when there is no such place', () async {
      expect(await page.refusal('schema', <String, Object?>{'kind': 'npc', 'at': '/position/hat'}), startsWith('No field at /position/hat.'));
      expect(await page.refusal('schema', <String, Object?>{'kind': 'behavior', 'name': 'animus:dance'}), startsWith('No action, condition, trigger or step animus:dance.'));
    });
  });

  group('the catalog', () {
    test('should have what the page itself knows', () async {
      const Set<String> ofServer = <String>{'commands', 'placeholders'};
      for (final String kind in catalogKinds) {
        final Json answer = await page.call('catalog', <String, Object?>{'kind': kind, 'limit': 1});
        expect(answer['total'], ofServer.contains(kind) ? 0 : greaterThan(0), reason: kind);
        if (ofServer.contains(kind)) expect(answer['note'], 'Only a paired server has these.');
      }
    });

    test('should be looked through', () async {
      final List<Json> bread = _items(await page.call('catalog', <String, Object?>{'kind': 'items', 'query': 'Bread'}));
      expect(bread, <Json>[<String, Object?>{'id': 'minecraft:bread'}]);
      expect(_items(await page.call('catalog', <String, Object?>{'kind': 'actions', 'query': 'action bar'})).single['id'], 'animus:actionbar');
      expect(_items(await page.call('catalog', <String, Object?>{'kind': 'text', 'query': 'sparkle'})).single['id'], '|animation.shop:sparkle|');
    });

    test('should name only templates that can be used', () async {
      for (final Json each in _items(await page.call('catalog', <String, Object?>{'kind': 'templates'}))) {
        if (each['kind'] == 'animation') continue;
        final Json made = await page.call('create', <String, Object?>{
          'revision': await page.revision(),
          'path': switch (each['kind']) {
            'behavior' => 'behaviors/town/new.json',
            'shop' => 'shops/town/new.json',
            _ => 'rigs/town/new.json',
          },
          'template': each['id'],
          'dryRun': true,
        });
        expect(_items(made, 'files'), isNotEmpty, reason: '$each');
      }
    });
  });
}
