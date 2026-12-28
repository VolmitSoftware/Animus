import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String market = '/shop/town%3Amarket?tab=settings';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  JsonMap json([String id = 'town:market']) => page.json(DocumentKind.shop, id)! as JsonMap;
  JsonMap shopModule(String id) => asMap(asMap(asMap(page.json(DocumentKind.npc, id))['modules'])['animus:shop']);
  Future<void> open({String at = market, double width = 1440, bool advanced = true, Map<String, Object?> more = const <String, Object?>{}}) async =>
      page = await TestPage.open(at: at, files: townFiles(more), advanced: advanced, width: width);
  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  Future<void> undo() => tap(RegExp('^Undo:'));

  Future<void> choose(String field, String option) async {
    page.driver.field(field).choose(option);
    await page.settle();
  }

  Future<void> radio(String option) async {
    page.driver.role('radio', option).tap();
    await page.settle();
  }

  Future<void> edit(String field, String text) async {
    page.driver.field(field).edit(text);
    await page.settle();
  }

  test('should write the title, and close and open the shop', () async {
    await open(advanced: false);
    await edit('Title', '&aFair');
    expect(json()['title'], '&aFair');
    await radio('Closed');
    expect(json()['closed'], 'Closed from the web editor');
    await edit('Reason', 'Back tomorrow');
    expect(json()['closed'], 'Back tomorrow');
    await radio('Open');
    expect(json().containsKey('closed'), isFalse);
    page.driver.mustBeSound();
  });

  test('should let an NPC open the shop, and take it off again', () async {
    await open(advanced: false);
    page.driver.text('Nobody yet').mustExist();
    await tap('Add NPC');
    page.driver.option(RegExp('^Greeter')).last.tap();
    await page.settle();
    expect(shopModule('examples/greeter')['shop'], 'town:market');
    page.driver.text('Nobody yet').mustBeGone();
    await tap('Take the shop off Greeter');
    expect(shopModule('examples/greeter'), isEmpty);
    page.driver.text('Greeter does not open it any more').mustExist();
    await undo();
    expect(shopModule('examples/greeter')['shop'], 'town:market');
  });

  test('should give one NPC a window of its own', () async {
    await open();
    await tap('Add NPC or trait group');
    page.driver.option(RegExp('^Greeter')).last.tap();
    await page.settle();
    await tap(RegExp(r'^Greeter$'));
    await choose('Window of Greeter', 'Trading screen');
    expect(shopModule('examples/greeter')['style'], 'native');
    await choose('Window of Greeter', 'As the shop');
    expect(shopModule('examples/greeter').containsKey('style'), isFalse);
  });

  test('should switch, sort and start the modes', () async {
    await open();
    await tap(RegExp('^Window'));
    page.driver.flip('Buys mode');
    await page.settle();
    expect(json()['modes'], <String>['buy', 'trade']);
    page.driver.flip('Buys mode');
    await page.settle();
    expect(json()['modes'], <String>['buy', 'trade', 'sell']);
    await choose('First mode', 'Trades');
    expect(json()['defaultMode'], 'trade');
    await choose('Opens as', 'Trading screen');
    expect(json()['style'], 'native');
  });

  test('should say when a layout has no list for the offers', () async {
    await open(more: <String, Object?>{
      'gui/inventories/town/plain.json': <String, Object?>{'schemaVersion': 1, 'title': 'Plain', 'resolution': '9x1', 'mask': <String>['         ']},
    });
    await tap(RegExp('^Window'));
    await tap(RegExp('^Layout'));
    page.driver.option(RegExp('^Plain')).last.tap();
    await page.settle();
    expect(json()['layout'], 'town:plain');
    page.driver.text(RegExp('list')).mustExist();
    page.driver.mustBeSound();
  });

  test('should add and size pages, and say how many offers go with one', () async {
    await open();
    page.driver.button(RegExp('^Food 5 offers 3 rows')).mustExist();
    await tap('Add page');
    expect(asList(json()['pages']), hasLength(3));
    await undo();
    await tap(RegExp('^Food 5 offers'));
    await choose('Rows', '1 row');
    expect(asMap(asList(json()['pages']).first)['rows'], 1);
    page.driver.text(RegExp('offers below the last row')).mustExist();
    await undo();
    await tap('Remove Tools');
    page.driver.text('Removed Tools with 1 offer').mustExist();
    expect(asList(json()['pages']), hasLength(1));
  });

  test('should turn a shop into a chest shop with its first chest, and back', () async {
    await open();
    await tap(RegExp('^Chests'));
    await tap('Add chest');
    expect(json()['containers'], <Object?>[
      <String, Object?>{'world': 'world', 'x': 0, 'y': 64, 'z': 0},
    ]);
    page.driver.text(RegExp('Trades come from')).mustExist();
    await tap('Remove Chest 1');
    expect(json().containsKey('containers'), isFalse);
    page.driver.mustBeSound();
  });

  test('should keep windows, rules and pages out of Simple', () async {
    await open(advanced: false);
    for (final String name in <String>['Window', 'Rules', 'Pages', 'Chests']) {
      page.driver.button(RegExp('^$name')).mustBeGone();
    }
    page.driver.text(RegExp('advanced settings are set')).mustExist();
  });

  test('should say in the Library how many offers a shop has and who opens it', () async {
    await open(at: '/shop/town%3Amarket');
    page.driver.tab('Library').tap();
    await page.settle();
    page.driver.button(RegExp('^Shops')).tap();
    await page.settle();
    page.driver.text('6 offers').first.mustExist();
  });

  test('should hold the settings on a phone', () async {
    await open(width: 390);
    await tap(RegExp('^Window'));
    page.driver.mustBeSound();
  });
}
