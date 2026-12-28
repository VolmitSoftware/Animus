import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart' show PageFind;
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String market = '/shop/town%3Amarket';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  JsonMap json([String id = 'town:market']) => page.json(DocumentKind.shop, id)! as JsonMap;
  JsonMap grid(String mode, {int at = 0, String id = 'town:market'}) => asMap(asMap(asList(json(id)['pages'])[at])[mode]);
  JsonMap offer(String mode, int slot, {int at = 0}) => asMap(grid(mode, at: at)['$slot']);
  Future<void> open({String at = market, double width = 1440, double height = 900, bool advanced = true, Map<String, Object?> more = const <String, Object?>{}}) async =>
      page = await TestPage.open(at: at, files: townFiles(more), advanced: advanced, width: width, height: height);
  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  Future<void> undo() => tap(RegExp('^Undo'));

  Future<void> pick(Pattern menu, Pattern entry) async {
    page.driver.button(menu).tap();
    await page.settle();
    page.driver.menuItem(entry).tap();
    await page.settle();
  }

  Future<void> choose(String field, String option) async {
    page.driver.field(field).choose(option);
    await page.settle();
  }

  Future<void> edit(String field, String text) async {
    page.driver.field(field).edit(text);
    await page.settle();
  }

  Future<void> enter(String field, String text) async {
    page.driver.field(field).edit(text);
    page.driver.field(field).press('Enter');
    await page.settle();
  }

  Future<void> item(Pattern field, String id) async {
    await tap(field);
    page.driver.focused.edit(id);
    page.driver.focused.press('Enter');
    await page.settle();
  }

  test('should list every offer under its mode and page, with its price', () async {
    await open();
    for (final String heading in <String>['Sells, Food', 'Sells, Tools', 'Buys, Food', 'Trades, Food']) {
      page.driver.role('heading', heading).mustExist();
    }
    page.driver.button('4 bread 12, sale 9').mustExist();
    page.driver.button('1 golden apple 8 in stock 250.5').mustExist();
    page.driver.button('1 diamond for 8 emeralds').mustExist();
    page.driver.mustBeSound();
  });

  test('should change what an offer gives, its amount and its price', () async {
    await open();
    await tap(RegExp('^16 wheat'));
    await edit('Pays', '5.5');
    expect(offer('sell', 11)['price'], 5.5);
    await edit('Takes, amount', '32');
    expect(asMap(offer('sell', 11)['item'])['count'], 32);
    page.driver.button(RegExp('^32 wheat')).mustExist();
    await undo();
    expect(asMap(offer('sell', 11)['item'])['count'], 16);
  });

  test('should change the kind of an offer at once, and say what that drops', () async {
    await open();
    await tap(RegExp('^4 bread'));
    await choose('Kind', 'Trade');
    expect(grid('buy').containsKey('10'), isFalse);
    expect(offer('trade', 10)['type'], 'trade');
    // Its row stays open in the list that it went to.
    page.driver.button('Add item to Takes').mustExist();
    await undo();
    expect(offer('buy', 10)['price'], 12);
  });

  test('should add an offer of the kind that is picked, and open it', () async {
    await open();
    await pick('Add offer', 'Buys');
    final Map<String, Object?> buys = grid('sell');
    expect(buys, hasLength(2));
    page.driver.field('Pays').mustExist();
    page.driver.text('7 offers').mustExist();
    await undo();
    expect(grid('sell'), hasLength(1));
  });

  test('should duplicate, move and remove an offer', () async {
    await open();
    await pick('More, 4 bread', 'Duplicate');
    expect(grid('buy'), hasLength(4));
    await undo();
    await pick('More, 4 bread', 'Move down');
    expect(asMap(offer('buy', 10)['item'])['id'], 'minecraft:golden_apple');
    expect(asMap(offer('buy', 12)['item'])['id'], 'minecraft:bread');
    await undo();
    await tap('Remove 4 bread');
    expect(grid('buy').containsKey('10'), isFalse);
    page.driver.text('Removed 4 bread').mustExist();
    page.driver.button('Undo').last.tap();
    await page.settle();
    expect(asMap(offer('buy', 10)['item'])['id'], 'minecraft:bread');
  });

  test('should keep the open row of an offer that moves, and write to its new place', () async {
    await open();
    await tap(RegExp('^4 bread'));
    await tap(RegExp('^Rules'));
    await tap(RegExp('^Placement'));
    await enter('Slot', '21');
    expect(offer('buy', 20)['id'], 'bread');
    await edit('Per player', '10');
    expect(asMap(offer('buy', 20)['limit'])['perPlayer'], 10);
    expect(grid('buy').containsKey('10'), isFalse);
    page.driver.field('Page').first.choose('Tools');
    await page.settle();
    final MapEntry<String, Object?> moved = grid('buy', at: 1).entries.firstWhere((MapEntry<String, Object?> each) => asMap(each.value)['id'] == 'bread');
    await edit('Per player', '11');
    expect(asMap(offer('buy', int.parse(moved.key), at: 1)['limit'])['perPlayer'], 11);
    page.driver.mustBeSound();
  });

  test('should refuse a slot outside the page and an id that another offer has', () async {
    await open();
    await tap(RegExp('^4 bread'));
    await tap(RegExp('^Placement'));
    await enter('Slot', '28');
    page.driver.text('Use 1 to 27').mustExist();
    page.driver.field('Slot').press('Escape');
    await enter('Id', 'golden-apple');
    page.driver.text('"golden-apple" is taken').mustExist();
    expect(offer('buy', 10)['id'], 'bread');
    await enter('Id', 'loaf');
    expect(offer('buy', 10)['id'], 'loaf');
  });

  test('should remove several offers in one step', () async {
    await open();
    await tap('Select');
    page.driver.button('Select 4 bread').tap();
    await page.settle();
    page.driver.button('Select 16 wheat').tap();
    await page.settle();
    page.driver.text('2 selected').mustExist();
    await tap('Remove');
    expect(grid('buy').containsKey('10'), isFalse);
    expect(grid('sell'), isEmpty);
    await tap('Undo');
    expect(grid('sell'), hasLength(1));
    await tap('Done');
    page.driver.button('Add offer').mustExist();
  });

  test('should pick offers by their rows as well, and keep the open one open', () async {
    await open();
    await tap(RegExp('^4 bread'));
    page.driver.button(RegExp('^Rules')).mustExist();
    await tap('Select');
    page.driver.button(RegExp('^Rules')).mustBeGone();
    await tap(RegExp('^4 bread'));
    await tap(RegExp('^16 wheat'));
    page.driver.text('2 selected').mustExist();
    await tap(RegExp('^4 bread'));
    page.driver.text('1 selected').mustExist();
    await tap('Done');
    page.driver.button(RegExp('^Rules')).mustExist();
  });

  test('should give a trade more items on each side, and move and remove them', () async {
    await open();
    await tap(RegExp('^1 diamond for'));
    await tap('Add item to Takes');
    expect(asList(offer('trade', 13)['needs']), hasLength(2));
    await edit('Takes 2, amount', '3');
    expect(asMap(asList(offer('trade', 13)['needs'])[1])['amount'], 3);
    await pick('More for Takes 2', 'Move up');
    expect(asMap(asList(offer('trade', 13)['needs'])[0])['amount'], 3);
    page.driver.button(RegExp(r'^Remove .* from Takes$')).first.tap();
    await page.settle();
    expect(asList(offer('trade', 13)['needs']), hasLength(1));
  });

  test('should show what a trade gives as its icon, until it has one of its own', () async {
    await open(advanced: false);
    await tap(RegExp('^1 diamond for'));
    page.driver.field('Icon').mustBeGone();
    await item('Gives, Diamond', 'minecraft:emerald');
    expect(asMap(asList(offer('trade', 13)['gives']).single)['item'], <String, Object?>{'id': 'minecraft:emerald'});
    expect(offer('trade', 13)['item'], <String, Object?>{'id': 'minecraft:emerald'});
    await undo();
    expect(offer('trade', 13)['item'], <String, Object?>{'id': 'minecraft:diamond'});

    await page.close();
    await open();
    await tap(RegExp('^1 diamond for'));
    await item(RegExp('^Icon'), 'minecraft:paper');
    expect(offer('trade', 13)['item'], <String, Object?>{'id': 'minecraft:paper'});
    await item('Gives, Diamond', 'minecraft:emerald');
    expect(offer('trade', 13)['item'], <String, Object?>{'id': 'minecraft:paper'}, reason: 'an icon of its own stays');
  });

  test('should drop the sale with its price and the limits with their last value', () async {
    await open();
    await tap(RegExp('^4 bread'));
    page.driver.field('Sale starts').mustExist();
    page.driver.field('Sale price').clear();
    await page.settle();
    expect(offer('buy', 10).containsKey('discount'), isFalse);
    page.driver.field('Sale starts').mustBeGone();
    await tap(RegExp('^Rules'));
    page.driver.field('Limits reset').clear();
    page.driver.field('Per player').clear();
    await page.settle();
    expect(offer('buy', 10).containsKey('limit'), isFalse);
  });

  test('should edit the commands of an offer in their rows', () async {
    await open();
    await tap(RegExp('^Starter kit'));
    await tap(RegExp(r'^give \{player\} minecraft:torch 16'));
    await edit('Command 1', 'give {player} minecraft:torch 32');
    page.driver.role('radio', 'Player').tap();
    await page.settle();
    expect(offer('buy', 14)['commands'], <Object?>[
      <String, Object?>{'command': 'give {player} minecraft:torch 32', 'as': 'player'},
    ]);
    await tap('Add command');
    expect(asList(offer('buy', 14)['commands']), hasLength(2));
  });

  test('should keep the focus while components are typed, and rest the fields that cannot read them yet', () async {
    await open();
    await tap(RegExp('^4 bread'));
    await tap(RegExp('^Item details'));
    final PageFind field = page.driver.field('bread, components');
    field.clear();
    field.focus();
    for (final String letter in '[custom_name="Hot"]'.split('')) {
      page.driver.type(letter);
      await page.settle(const Duration(milliseconds: 40));
      expect(field.isFocused, isTrue, reason: 'after $letter');
      if (letter == '[') expect(page.driver.field('bread, model number').isDisabled, isTrue);
    }
    expect(asMap(offer('buy', 10)['item'])['components'], '[custom_name="Hot"]');
    expect(page.driver.field('bread, model number').isDisabled, isFalse);
  });

  test('should write enchantments and a model number into the components', () async {
    await open();
    await tap(RegExp('^1 iron pickaxe'));
    await tap(RegExp('^Item details'));
    await tap('Add enchantment');
    page.driver.option('Efficiency').tap();
    await page.settle();
    await edit('iron pickaxe, level of Efficiency', '3');
    expect(asMap(offer('buy', 4, at: 1)['item'])['components'], contains('efficiency'));
    await edit('iron pickaxe, model number', '7');
    expect(asMap(offer('buy', 4, at: 1)['item'])['components'], contains('custom_model_data'));
    await tap('Remove Efficiency');
    page.driver.field('iron pickaxe, model number').clear();
    await page.settle();
    expect(asMap(offer('buy', 4, at: 1)['item']).containsKey('components'), isFalse);
  });

  test('should find offers by what they are about, once there are many', () async {
    await open();
    page.driver.role('searchbox', 'Search offers').mustBeGone();
    await pick('Add offer', 'Sells');
    await pick('Add offer', 'Sells');
    page.driver.role('searchbox', 'Search offers').edit('wheat');
    await page.settle();
    page.driver.button(RegExp('^16 wheat')).mustExist();
    page.driver.button(RegExp('^4 bread')).mustBeGone();
    page.driver.role('searchbox', 'Search offers').edit('nothing like it');
    await page.settle();
    page.driver.text('No offer fits "nothing like it"').mustExist();
  });

  test('should open an offer from its slot in the preview, and turn the preview to it', () async {
    await open();
    page.driver.button(RegExp('^Slot 11, Bread')).tap();
    await page.settle();
    page.driver.field('Price').mustExist();
    page.driver.field('Per player').mustBeGone();
    await tap(RegExp('^16 wheat'));
    page.driver.button(RegExp('^Slot 12, Wheat')).mustExist();
    await tap(RegExp('^1 iron pickaxe'));
    expect(page.driver.field('Page').first.value, 'Tools');
  });

  test('should draw the trading screen, with what is sold out crossed', () async {
    await open();
    await choose('Shown as', 'Trading screen');
    page.driver.text('Players get the chest window').mustExist();
    page.driver.role('group', RegExp('^Trading screen: ')).mustExist();
    page.driver.button('Show as').tap();
    await page.settle();
    page.driver.role('menuitemcheckbox', 'Sold out').tap();
    await page.settle();
    page.driver.button(RegExp('Golden apple, unavailable')).mustExist();
    page.driver.mustBeSound();
  });

  test('should show a problem of an offer on its row and in its field', () async {
    await open(more: <String, Object?>{
      'shops/town/odd.json': <String, Object?>{
        'schemaVersion': 1,
        'id': 'town:odd',
        'title': 'Odd',
        'pages': <Object?>[
          <String, Object?>{
            'rows': 1,
            'buy': <String, Object?>{
              '3': <String, Object?>{'type': 'buy', 'item': <String, Object?>{'id': 'minecraft:bread'}, 'price': -2},
              '30': <String, Object?>{'type': 'buy', 'item': <String, Object?>{'id': 'minecraft:cake'}, 'price': 2},
            },
          },
        ],
      },
    }, at: '/shop/town%3Aodd');
    page.driver.button(RegExp('^1 bread.*problem')).tap();
    await page.settle();
    page.driver.text('Expected at least 0').mustExist();
    page.driver.button(RegExp('^1 cake.*problem')).mustExist();
  });

  test('should leave ids, slots, limits and picking several to Advanced', () async {
    await open(advanced: false);
    page.driver.button('Select').mustBeGone();
    await tap(RegExp('^4 bread'));
    page.driver.field('Price').mustExist();
    page.driver.button(RegExp('^Name and lore')).mustExist();
    for (final String name in <String>['Rules', 'Placement', 'Item details']) {
      page.driver.button(RegExp('^$name')).mustBeGone();
    }
    page.driver.field('Shown as').mustBeGone();
  });

  test('should find a rule of an offer from the search of the file', () async {
    await open();
    page.driver.role('searchbox', 'Find a setting').edit('per player');
    await page.settle();
    await tap(RegExp('^4 bread'));
    page.driver.field('Per player').mustExist();
    page.driver.field('Price').mustBeGone();
  });

  test('should hold the offers and the preview on a phone', () async {
    await open(width: 390, height: 844);
    await tap(RegExp('^4 bread'));
    await edit('Price', '13');
    expect(offer('buy', 10)['price'], 13);
    page.driver.tab('Preview').tap();
    await page.settle();
    page.driver.button(RegExp('^Slot 13, Golden apple')).tap();
    await page.settle();
    page.driver.button(RegExp('^1 golden apple')).mustExist();
    page.driver.mustBeSound();
  });
}
