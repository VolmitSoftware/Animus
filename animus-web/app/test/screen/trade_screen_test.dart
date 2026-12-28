// Where the client's MerchantScreen puts the offers of a villager.
import 'package:animus_editor/logic/gui/shop_offers.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/mc/gui/screen/trade_screen.dart';
import 'package:test/test.dart';

import '../support/screen_font.dart';

ShopGoods _goods(String id, [int count = 1]) => ShopGoods.of(WindowItem('minecraft:$id', count: count, name: '§f$id'));

ShopOffer _offer(int index, {bool second = false, bool spent = false}) => ShopOffer(
  entryId: 'e$index',
  key: '0:buy:$index',
  costA: _goods('emerald', 4),
  costB: second ? _goods('book') : null,
  result: _goods('bread', 2),
  uses: (uses: spent ? 3 : 0, most: 3),
);

ScreenSheet _drawn(List<ShopOffer> offers, {String? chosen, double scroll = 0, (double, double)? pointer}) {
  final ScreenSheet sheet = testSheet(pointer: pointer, room: 200);
  TradeScreen.draw(sheet, title: 'Market', offers: offers, chosen: chosen, scroll: scroll);
  return sheet;
}

Iterable<SpriteMark> _sprites(ScreenSheet sheet, String name) => sheet.marks.whereType<SpriteMark>().where((SpriteMark mark) => mark.sprite == name);

void main() {
  test('should list each offer as a button with its goods and an arrow', () {
    final ScreenSheet sheet = _drawn(<ShopOffer>[_offer(0), _offer(1, second: true)]);
    expect(
      <(int, int, int?, int?)>[for (final SpriteMark mark in _sprites(sheet, 'widget/button')) (mark.x, mark.y, mark.width, mark.height)],
      <(int, int, int?, int?)>[(5, 18, 88, 20), (5, 38, 88, 20)],
    );
    expect(
      <(String, int, int)>[for (final ItemMark mark in sheet.marks.whereType<ItemMark>()) (mark.item.key, mark.x, mark.y)],
      <(String, int, int)>[('emerald', 10, 19), ('bread', 73, 19), ('emerald', 10, 39), ('book', 40, 39), ('bread', 73, 39)],
    );
    expect(_sprites(sheet, 'container/villager/trade_arrow').first, const SpriteMark('container/villager/trade_arrow', 60, 22));
    expect(_sprites(sheet, 'container/villager/scroller_disabled').single.x, 94);
  });

  test('should name the parts of the screen at the places of the client', () {
    final ScreenSheet sheet = _drawn(<ShopOffer>[_offer(0)]);
    final Map<String, (int, int)> words = <String, (int, int)>{for (final WordsMark mark in sheet.marks.whereType<WordsMark>()) mark.text: (mark.x, mark.y)};
    expect(words['Market'], (187 - sheet.font.width(sheet.marks.whereType<WordsMark>().first.runs) ~/ 2, 6));
    expect(words['Inventory'], (107, 72));
    expect(words['Trades']!.$2, 6);
  });

  test('should lay the goods of the chosen offer into the slots, and cross out one that is used up', () {
    final ScreenSheet chosen = _drawn(<ShopOffer>[_offer(0), _offer(1, second: true)], chosen: '0:buy:1');
    expect(<int>[for (final ItemMark mark in chosen.marks.whereType<ItemMark>().where((ItemMark mark) => mark.y == 37)) mark.x], <int>[136, 162, 220]);
    final ScreenSheet spent = _drawn(<ShopOffer>[_offer(0, spent: true)], chosen: '0:buy:0');
    expect(_sprites(spent, 'container/villager/out_of_stock').single, const SpriteMark('container/villager/out_of_stock', 182, 35));
    expect(_sprites(spent, 'container/villager/trade_arrow_out_of_stock'), hasLength(1));
    expect(<int>[for (final ItemMark mark in spent.marks.whereType<ItemMark>().where((ItemMark mark) => mark.y == 37)) mark.x], <int>[136]);
  });

  test('should scroll through more than seven offers', () {
    final List<ShopOffer> offers = <ShopOffer>[for (int at = 0; at < 10; at++) _offer(at)];
    expect(TradeScreen.reach(10), 61);
    expect(TradeScreen.reach(6), 0);
    final ScreenSheet end = _drawn(offers, scroll: 61);
    expect(_sprites(end, 'container/villager/scroller').single.y, 18 + 112);
    expect(end.spots.last.id, '0:buy:9');
    expect(end.spots.last.y + end.spots.last.height, 157);
    expect(end.spots.first.y, 18);
    expect(end.spots.first.height, 19);
    expect(TradeScreen.shows(9, 0, 10), 61);
    expect(TradeScreen.shows(0, 61, 10), 0);
    expect(TradeScreen.shows(3, 10, 10), 10);
  });

  test('should tell about the item under the pointer', () {
    String? told(double x) => _drawn(
      <ShopOffer>[_offer(0, second: true)],
      pointer: (x, 25),
    ).marks.whereType<WordsMark>().map((WordsMark mark) => mark.text).where(const <String>{'emerald', 'book', 'bread'}.contains).firstOrNull;
    expect(<String?>[told(12), told(27), told(45), told(62), told(80)], <String?>['emerald', null, 'book', null, 'bread']);
    expect(_sprites(_drawn(<ShopOffer>[_offer(0)], pointer: (12, 25)), 'widget/button_highlighted'), hasLength(1));
  });

  test('should say what an offer is about', () {
    expect(_drawn(<ShopOffer>[_offer(0, second: true, spent: true)]).spots.single.label, '4 Emerald and 1 Book for 2 Bread, unavailable');
  });
}
