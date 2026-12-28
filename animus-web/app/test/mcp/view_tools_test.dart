import 'package:animus_editor/frame/editor_view.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:mcp_link/mcp_link.dart';
import 'package:test/test.dart';

import '../support/page.dart';
import '../support/test_link.dart';

void main() {
  late TestPage page;

  setUp(() async {
    page = await TestPage.open(at: '/npc/examples%2Fgreeter');
    await page.allow(Access.edit);
  });

  tearDown(() => page.close());

  test('should tell the tabs of the open file', () async {
    final Json views = await page.call('views');
    expect(views, allOf(containsPair('shows', 'file'), containsPair('file', 'npcs/examples/greeter.json'), containsPair('tab', 'basics')));
    expect(views['tabs'], contains('movement'));
  });

  test('should open a file at a tab, a place and a dock', () async {
    Json views = await page.call('open', <String, Object?>{'path': 'npcs/examples/shopkeeper.json', 'tab': 'movement', 'dock': 'problems'});
    expect(views, allOf(containsPair('file', 'npcs/examples/shopkeeper.json'), containsPair('tab', 'movement'), containsPair('dock', 'problems')));
    views = await page.call('open', <String, Object?>{'path': 'npcs/examples/greeter.json', 'at': '/position/x'});
    expect(page.address, startsWith('/npc/examples%2Fgreeter'));
    expect(views['file'], 'npcs/examples/greeter.json');
  });

  test('should turn to the lists', () async {
    expect(await page.call('open', <String, Object?>{'view': 'library', 'kind': 'shop'}), allOf(containsPair('list', 'library'), containsPair('kind', 'shop')));
    expect(await page.call('open', <String, Object?>{'view': 'overview'}), containsPair('shows', 'overview'));
    expect(page.address, isEmpty);
  });

  test('should say what cannot be opened', () async {
    expect(await page.refusal('open'), 'Name either a path or a view.');
    expect(await page.refusal('open', <String, Object?>{'view': 'server'}), 'This workspace has no server.');
    expect(await page.refusal('open', <String, Object?>{'path': 'npcs/examples/greeter.json', 'at': '/hat'}), 'Missing field hat.');
    expect(await page.refusal('open', <String, Object?>{'path': 'npcs/examples/greeter.json', 'tab': 'hat'}), endsWith('it has no tab hat. animus_views lists them.'));
    expect(await page.refusal('open', <String, Object?>{'path': 'npcs/examples/greeter.json', 'dock': 'hat'}), endsWith('animus_views lists the tabs.'));
  });

  test('should wait while a dialog is open', () async {
    page.driver.run(() => page.editor.actions.newFile(const NewFile(kind: DocumentKind.shop)));
    await page.settle();
    expect(await page.call('views'), containsPair('dialogOpen', true));
    expect(await page.refusal('open', <String, Object?>{'view': 'overview'}), 'Finish the current editor action first.');
  });

  group('a run of a behavior', () {
    const String path = 'behaviors/greeter/greeter.json';

    List<Json> items(Json answer, String key) => <Json>[for (final Object? each in answer[key]! as List<Object?>) each! as Json];

    test('should tell what players see, in order', () async {
      final Json answer = await page.call('test', <String, Object?>{'path': path, 'npc': 'npcs/examples/greeter.json'});
      final Json run = items(answer, 'runs').single;
      expect(<Object?>[for (final Json each in items(run, 'events')) each['event']], <String>['look', 'say', 'play-sound']);
      expect(items(run, 'steps').where((Json each) => each.containsKey('says')).single['at'], '/routines/main/steps/1/else/steps/0');
      expect(answer['state'], isNotEmpty);
    });

    test('should keep what an earlier event has set', () async {
      final Json answer = await page.call('test', <String, Object?>{
        'path': path,
        'events': <Json>[<String, Object?>{'trigger': 'click'}, <String, Object?>{'trigger': 'click'}],
      });
      final List<Json> runs = items(answer, 'runs');
      expect(items(runs.last, 'steps').map((Json each) => each['at']), isNot(contains('/routines/main/steps/1/else/steps/0')));
    });

    test('should ask and take an answer', () async {
      await page.call('create', <String, Object?>{'revision': await page.revision(), 'path': 'behaviors/town/ask.json', 'template': 'question'});
      final Json asked = await page.call('test', <String, Object?>{'path': 'behaviors/town/ask.json'});
      final Json open = asked['open']! as Json;
      final Json answered = await page.call('test', <String, Object?>{
        'path': 'behaviors/town/ask.json',
        'events': <Json>[
          <String, Object?>{'trigger': (items(asked, 'starts').first)['trigger']},
          <String, Object?>{'dialogue': open['dialogue'], 'option': items(open, 'options').first['option']},
        ],
      });
      expect(items(answered, 'runs'), hasLength(2));
    });

    test('should name the triggers when there is no such one', () async {
      expect(await page.refusal('test', <String, Object?>{'path': path, 'events': <Json>[<String, Object?>{'trigger': 'wave'}]}), 'No trigger wave. There are click, near, entry.');
      expect(await page.refusal('test', <String, Object?>{'path': 'npcs/examples/greeter.json'}), 'npcs/examples/greeter.json is no behavior.');
    });
  });
}
