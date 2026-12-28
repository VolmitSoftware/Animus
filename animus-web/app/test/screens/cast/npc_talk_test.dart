import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'cast.dart';

const String _shop = 'animus:shop', _gui = 'animus:gui', _hire = 'animus:hire';

JsonMap _behavior(String id, {List<Object?> triggers = const <Object?>[], bool server = false}) => <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'id': id,
      if (server) 'server': true,
      'entry': 'main',
      'triggers': triggers,
      'routines': <String, Object?>{'main': <Object?>[]},
    };

/// A shop, two behaviors, a chest GUI and a second NPC.
final JsonMap _town = <String, Object?>{
  'npcs/town/baker.json': npcOf('baker'),
  'behaviors/town/hello.json': _behavior('town:hello', triggers: <Object?>[<String, Object?>{'type': 'click', 'button': 'right'}]),
  'behaviors/town/watch.json': _behavior('town:watch'),
  'behaviors/town/clock.json': _behavior('town:clock', server: true),
  'shops/town/market.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': 'town:market', 'title': 'Market', 'pages': <Object?>[]},
  'gui/inventories/town/bank.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': 'town:bank', 'title': 'Bank', 'rows': 3, 'slots': <String, Object?>{}},
};

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> talk({JsonMap more = const <String, Object?>{}, JsonMap files = const <String, Object?>{}, bool advanced = true, double width = 1440}) async =>
      page = await openGuard(more: more, files: <String, Object?>{..._town, ...files}, tab: 'talk-and-trade', advanced: advanced, width: width);

  JsonMap module(String key) => asMap(asMap(page.guard['modules'])[key]);

  test('should add behaviors, order them and take one off', () async {
    await talk();
    await page.pick('Add behavior', 'hello');
    await page.pick('Add behavior', 'watch');
    expect(page.guard['behaviors'], <String>['town:hello', 'town:watch']);
    page.driver.role('group', 'Behaviors').role('group', 'Watch').press('Alt+ArrowUp');
    await page.settle();
    expect(page.guard['behaviors'], <String>['town:watch', 'town:hello']);
    await page.press('Remove Watch');
    await page.press('Remove Hello');
    expect(page.guard.containsKey('behaviors'), isFalse);
    page.driver.text('No behaviors').mustExist();
  });

  test('should not offer what runs for the whole server, and name one that is missing', () async {
    await talk(more: <String, Object?>{'behaviors': <Object?>['town:clock', 'town:gone']});
    page.driver.text('Runs for the whole server').mustExist();
    page.driver.text('Not in this workspace').mustExist();
    page.driver.button('Add behavior').tap();
    await page.settle();
    page.driver.option(RegExp('^Hello town:hello')).mustExist();
    page.driver.button(RegExp('^Clock town:clock')).mustBeGone();
  });

  test('should make a conversation and give it to the NPC', () async {
    await talk(advanced: false);
    await page.press('New conversation');
    final String title = page.driver.dialog().name;
    expect(title, isNotEmpty);
    page.driver.dialog().field('Name')
      ..edit('Small talk')
      ..press('Enter');
    await page.settle();
    expect(page.npc('town/guard')['behaviors'], <String>['town:small-talk']);
    expect(page.json(DocumentKind.behavior, 'town:small-talk'), isNotNull);
  });

  test('should open a shop on a click, and lose the whole module with it', () async {
    await talk();
    await page.pick(RegExp('^Shop, '), 'market');
    expect(module(_shop), <String, Object?>{'shop': 'town:market'});
    page.driver.role('radiogroup', 'Shop opens on').choose('Left click');
    await page.settle();
    expect(module(_shop)['openOn'], 'left');
    await page.press('Clear Shop');
    expect(page.guard.containsKey('modules'), isFalse);
    page.driver.text('Shop taken off').mustExist();
  });

  test('should open a chest GUI, with a hologram that follows it', () async {
    await talk(files: <String, Object?>{
      'gui/holograms/town/sign.json': <String, Object?>{'schemaVersion': 1, 'id': 'town:sign', 'lines': <Object?>[<String, Object?>{'text': 'Welcome'}]},
    });
    await page.pick(RegExp('^Opens a GUI, '), 'bank');
    expect(module(_gui)['open'], <String, Object?>{'id': 'town:bank'});
    await page.pick(RegExp('^Hologram that follows it, '), 'sign');
    await page.typeIn('Hologram at Y', '2.5');
    expect(module(_gui)['hologram'], <String, Object?>{'id': 'town:sign', 'offset': <num>[0, 2.5, 0]});
    await page.press('Clear Opens a GUI');
    await page.press('Clear Hologram that follows it');
    expect(page.guard.containsKey('modules'), isFalse);
  });

  test('should say which of two answers a click', () async {
    await talk(more: <String, Object?>{
      'behaviors': <Object?>['town:hello'],
      'modules': <String, Object?>{_shop: <String, Object?>{'shop': 'town:market'}, _gui: <String, Object?>{'open': <String, Object?>{'id': 'town:bank'}}},
    });
    page.driver.role('group', 'Opens a GUI').text(RegExp('shop')).mustExist();
  });

  test('should pass clicks on to another NPC', () async {
    await talk();
    await page.pick(RegExp('^Passes clicks to, '), 'baker');
    expect(page.guard['clickRedirect'], anyOf('town/baker', page.npc('town/baker')['uuid']));
    await page.press('Clear Passes clicks to');
    expect(page.guard.containsKey('clickRedirect'), isFalse);
  });

  test('should be hired for money and items', () async {
    await talk();
    await page.press('Add Can be hired');
    await page.typeIn('Price', '250');
    await page.press('Item 1, empty');
    await page.pick('Change Item 1, Choose', 'emerald');
    await page.typeIn('Item 1, amount', '3');
    expect(module(_hire)['price'], 250);
    final List<Object?> items = asList(module(_hire)['items']);
    expect(asMap(items.single)['id'], 'minecraft:emerald');
    expect(asMap(items.single).values, contains(3));
  });

  test('should keep stored items, and say so when all of them go', () async {
    await talk();
    await page.group('Stored items');
    page.driver.field('Slots').choose('18');
    await page.settle();
    await page.press('Slot 10, empty');
    await page.pick('Change Slot 10, Choose', 'bread');
    expect(page.guard['inventory'], <String, Object?>{'size': 18, 'slots': <String, Object?>{'9': <String, Object?>{'id': 'minecraft:bread'}}});
    await page.typeIn('Slot 10, components', '[custom_name="Fresh"]');
    expect(asMap(asMap(asMap(page.guard['inventory'])['slots'])['9'])['components'], '[custom_name="Fresh"]');
    page.driver.field('Slots').choose('9');
    await page.settle();
    page.driver.button(RegExp('^Slot 10, Bread, Slot 10 is past the size of 9')).mustExist();
    page.driver.field('Slots').choose('None');
    await page.settle();
    expect(page.guard.containsKey('inventory'), isFalse);
    page.driver.text('Stored items removed').mustExist();
    await page.undo();
    expect(asMap(page.guard['inventory'])['size'], 9);
  });

  test('should show less in Simple, and fit a phone', () async {
    await talk(advanced: false, width: 390);
    page.driver.button(RegExp('^Shop, ')).mustExist();
    page.driver.button('Add Can be hired').mustBeGone();
    page.driver.button(RegExp('^Stored items')).mustBeGone();
    page.driver.mustBeSound();
  });
}
