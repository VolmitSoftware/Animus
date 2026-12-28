import 'dart:math' as math;

import '../../../logic/gui/gui_text.dart';
import '../../../logic/gui/shop_offers.dart';
import '../../../logic/gui/shop_viewer.dart';
import '../../../logic/gui/window_item.dart';
import '../../../logic/inspect/named_ids.dart' show idName;
import '../../npc/mc_text.dart';
import 'chest_screen.dart';
import 'screen_sheet.dart';
import 'tooltip.dart';

/// The trading screen of a villager, `MerchantScreen`.
abstract final class TradeScreen {
  static const int width = 276, height = 166;

  static const int _left = 5, _top = 18, _rowWidth = 88, _rowHeight = 20, _room = 139, _barHeight = 27;

  /// How far a list of [count] offers can scroll, in pixels of the game.
  static int reach(int count) => math.max(0, count * _rowHeight - _room);

  /// The nearest [scroll] that shows the whole offer at [index].
  static double shows(int index, double scroll, int count) =>
      scroll.clamp(index * _rowHeight + _rowHeight - _room, index * _rowHeight).clamp(0, reach(count)).toDouble();

  /// Whether a place is in the list of offers or on its bar, and which.
  static bool inList(double x, double y) => x >= _left && x < 100 && y >= _top && y < _top + _room;
  static bool onBar(double x, double y) => inList(x, y) && x >= 94;

  /// How far the list moves for each pixel of its bar.
  static double perBarPixel(int count) => reach(count) / (_room - _barHeight);

  static (int, int) _own(int index) => (108 + index % 9 * 18, index < 27 ? 84 + index ~/ 9 * 18 : 142);

  /// The spot of what the chosen offer gives.
  static const String result = 'result';

  /// Draws the screen with a spot for each offer that shows. [chosen] is the
  /// key of the offer whose goods lie in the slots on the right. With [takes]
  /// the last one has a spot as well.
  static void draw(
    ScreenSheet sheet, {
    required String title,
    required List<ShopOffer> offers,
    String? chosen,
    double scroll = 0,
    Carried carried = const <WindowItem?>[],
    bool takes = false,
  }) {
    sheet.sprite('container/villager', 0, 0);
    final ShopOffer? open = offers.where((ShopOffer offer) => offer.key == chosen).firstOrNull ?? offers.firstOrNull;
    if (open != null && open.uses.spent) sheet.sprite('container/villager/out_of_stock', 182, 35);
    final List<McTextRun> name = guiSectionRuns(title, defaultColor: windowInk);
    const List<McTextRun> trades = <McTextRun>[McTextRun('Trades', color: windowInk)];
    sheet
      ..words(name, 49 + width ~/ 2 - sheet.font.width(name) ~/ 2, 6, shadow: false)
      ..words(const <McTextRun>[McTextRun('Inventory', color: windowInk)], 107, height - 94, shadow: false)
      ..words(trades, 5 - sheet.font.width(trades) ~/ 2 + 48, 6, shadow: false);
    WindowItem? pointed = _payment(sheet, chosen == null ? null : open);
    pointed = carriedScreen(sheet, carried, _own) ?? pointed;
    final double at = scroll.clamp(0, reach(offers.length)).toDouble();
    sheet.crop(_left, _top, _rowWidth, _room, () {
      for (final (int index, ShopOffer offer) in offers.indexed) {
        final int y = _top + index * _rowHeight - at.round();
        if (y + _rowHeight <= _top || y >= _top + _room) continue;
        pointed = _offer(sheet, offer, y) ?? pointed;
      }
    });
    _bar(sheet, at, reach(offers.length));
    if (takes && chosen != null && open != null && !open.uses.spent) sheet.spots.add(ScreenSpot(result, 215, 32, 26, 26, 'Take ${_say(open.result)}'));
    if (pointed case final WindowItem item) itemTooltip(sheet, item);
  }

  static WindowItem? _payment(ScreenSheet sheet, ShopOffer? offer) {
    WindowItem? pointed;
    for (final (ShopGoods? goods, int x) in <(ShopGoods?, int)>[
      (offer?.costA, 136),
      (offer?.costB, 162),
      (offer == null || offer.uses.spent ? null : offer.result, 220),
    ]) {
      if (slotScreen(sheet, goods?.shown, x, 37)) pointed = goods?.shown;
    }
    return pointed;
  }

  static WindowItem? _offer(ScreenSheet sheet, ShopOffer offer, int y) {
    final int from = math.max(y, _top), to = math.min(y + _rowHeight, _top + _room);
    final bool over = sheet.hovers(_left, from, _rowWidth, to - from);
    sheet.sprite(over ? 'widget/button_highlighted' : 'widget/button', _left, y, width: _rowWidth, height: _rowHeight);
    void goods(WindowItem? item, int x) {
      if (item != null) sheet.item(ScreenItem.of(item.id, components: item.components, head: item.head), _left + x, y + 1, count: item.count);
    }

    goods(offer.costA.shown, 5);
    goods(offer.costB?.shown, 35);
    sheet.sprite(offer.uses.spent ? 'container/villager/trade_arrow_out_of_stock' : 'container/villager/trade_arrow', _left + 55, y + 4);
    goods(offer.result.shown, 68);
    sheet.spots.add(ScreenSpot(offer.key, _left, from, _rowWidth, to - from, offerWords(offer)));
    if (!over) return null;
    final double x = sheet.pointer!.$1 - _left;
    return x < 20 ? offer.costA.shown : (x > 30 && x < 50 ? offer.costB?.shown : (x > 65 ? offer.result.shown : null));
  }

  static void _bar(ScreenSheet sheet, double scroll, int reach) {
    if (reach == 0) return sheet.sprite('container/villager/scroller_disabled', 94, _top);
    sheet.sprite('container/villager/scroller', 94, _top + (scroll * (_room - _barHeight) / reach).floor());
  }
}

/// "4 bread and 2 cake for 1 emerald".
String offerWords(ShopOffer offer) {
  final ShopGoods? second = offer.costB;
  return '${_say(offer.costA)}${second == null ? '' : ' and ${_say(second)}'} for ${_say(offer.result)}${offer.uses.spent ? ', unavailable' : ''}';
}

String _say(ShopGoods goods) => switch (goods.label) {
  null => '${goods.count} ${idName(goods.item)}',
  final String label when label == 'Free' || label.startsWith('Pays') => label.toLowerCase(),
  final String label => 'price $label',
};
