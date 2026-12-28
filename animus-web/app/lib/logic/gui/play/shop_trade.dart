/// One purchase of the player who tries a shop, as `ShopTransactions` does it.
library;

import 'dart:math' as math;

import '../../inspect/behavior_facts.dart' show samplePlayerName, samplePlayerUuid;
import '../../offline/stage_event.dart';
import '../gui_json.dart';
import '../shop_board.dart';
import '../shop_texts.dart';
import '../shop_viewer.dart';
import '../window_item.dart';
import 'sample_player.dart';

/// What a purchase came to: the words the player reads, and what happened.
final class ShopTrade {
  const ShopTrade._(this.done, this.says, this.viewer, this.events, this.closes);

  final bool done;

  /// With its colour codes.
  final String says;

  /// The limits and the stock as they are now.
  final ShopViewer viewer;
  final List<StageEvent> events;
  final bool closes;

  /// Buys [offer] of [shop]. A [fullStack] is what a click with Shift asks for.
  factory ShopTrade.of(JsonMap shop, BoardOffer offer, SamplePlayer player, ShopViewer viewer, {bool fullStack = false, int tick = 0}) {
    final JsonMap entry = offer.entry;
    final String type = shopEntryType(entry), id = '${entry['id']}';
    final WindowItem item = shopItem(asMap(entry['item']));
    final int base = item.count;
    final int levelsEach = asInt(entry['levels']) ?? 0;
    final bool strict = (shopWord(entry['match'] ?? shop['match']) ?? 'strict') == 'strict', drops = entry['dropWhenFull'] == true;
    final List<(WindowItem, int)> needs = _goods(entry['needs']), gives = _goods(entry['gives']);
    int units = type == 'buy' || type == 'sell' ? (fullStack && entry['allowStack'] == true ? math.max(base, stackOf(item.id)) : base) : 1;
    double price = 0;

    String said(int units) => switch (type) {
      _ when entry['book'] is String => shopText('bookCopy', <String, String>{'title': entry['book']! as String}),
      'trade' => <String>[for (final (WindowItem give, int amount) in gives) amountOf(give, amount)].join(', '),
      'command' => asString(asMap(entry['display'])['name']) ?? amountOf(item, base),
      _ => amountOf(item, units > 0 ? units : base),
    };
    ShopTrade refused(String key, {String reason = ''}) => ShopTrade._(
      false,
      shopText(key, <String, String>{
        'levels': '$levelsEach',
        'item': said(0),
        'price': shopPrice(price),
        'reason': reason,
        'shop': asString(shop['title']) ?? '',
      }),
      viewer,
      const <StageEvent>[],
      false,
    );
    ShopTrade lacking(WindowItem need, int amount) =>
        refused('notEnoughItems', reason: '${amountOf(need, amount)}; you have ${math.min(player.count(need, strict: strict), amount)}');

    if (type == 'static') return refused('notTradable');
    if (!viewer.may(entry['permission'])) return refused('noPermission');
    if (type == 'sell') {
      final int held = player.count(item, strict: strict);
      if (held == 0) return refused('nothingToSell');
      if (held < units) {
        if (entry['sellPartial'] != true) return lacking(item, units);
        units = held;
      }
    }
    price = shopEntryPrice(entry, viewer);
    if (type == 'buy' || type == 'sell') price = _scaled(price, units, base);
    final int levels = type == 'buy' ? (levelsEach * units + base - 1) ~/ base : levelsEach;
    final JsonMap limit = asMap(entry['limit']), stock = asMap(entry['stock']);
    bool short(Object? most, Map<String, int> used) => asInt(most) != null && asInt(most)! - (used[id] ?? 0) < units;
    if (short(stock['maximum'], viewer.stock)) return refused('outOfStock');
    if (short(limit['perPlayer'], viewer.used) || short(limit['global'], viewer.all)) return refused('limitReached');

    String? failure;
    WindowItem? lacks;
    int lacksAmount = 0;
    int dropped = 0;
    bool hand(WindowItem what, int amount) {
      if (!drops && player.room(what) < amount) {
        failure = 'inventoryFull';
        return false;
      }
      dropped += player.add(what, amount);
      return true;
    }

    bool pay() {
      if (player.levels < levels) {
        failure = 'notEnoughLevels';
        return false;
      }
      if (player.money < price) {
        failure = 'insufficientFunds';
        return false;
      }
      player
        ..levels -= levels
        ..money -= price;
      return true;
    }

    final bool done = player.together(() {
      switch (type) {
        case 'buy':
          if (!drops && player.room(item) < units) {
            failure = 'inventoryFull';
            return false;
          }
          return pay() && hand(item, units);
        case 'sell':
          player.remove(item, units, strict: strict);
          player.money += price;
          return true;
        case 'trade':
          for (final (WindowItem need, int amount) in needs) {
            if (player.remove(need, amount, strict: strict)) continue;
            lacks = need;
            lacksAmount = amount;
            return false;
          }
          for (final (WindowItem give, int amount) in gives) {
            if (!hand(give, amount)) return false;
          }
          if (entry['book'] is String && !hand(WindowItem('minecraft:written_book', name: entry['book']! as String), 1)) return false;
          return pay();
        default:
          return pay();
      }
    });
    if (lacks case final WindowItem need) return lacking(need, lacksAmount);
    if (!done) return refused(failure ?? 'failed');

    final List<StageEvent> events = <StageEvent>[];
    void tell(String kind, JsonMap values) => events.add(StageEvent(tick, '', kind, values));
    const String name = samplePlayerName, uuid = samplePlayerUuid;
    final String key = switch (type) {
      'buy' => price > 0 ? 'bought' : 'boughtFree',
      'sell' => 'sold',
      'trade' => 'traded',
      _ => 'purchased',
    };
    final String what = said(units), cost = shopPrice(price);
    final String says = shopText(key, <String, String>{'levels': '$levelsEach', 'item': what, 'price': cost, 'reason': ''});
    if (dropped > 0) tell('dropped', <String, Object?>{'amount': dropped});
    for (final JsonMap command in asList(entry['commands']).map(asMap)) {
      tell('command', <String, Object?>{
        'as': command['as'] == 'player' ? 'player' : 'console',
        'command': '${command['command'] ?? ''}'
            .replaceAll('{player}', name)
            .replaceAll('{uuid}', uuid)
            .replaceAll('{amount}', '$units')
            .replaceAll('{price}', _plain(price)),
      });
    }
    if (entry['broadcast'] case final String text when text.trim().isNotEmpty) {
      tell('message', <String, Object?>{'to': 'all', 'text': text.replaceAll('{player}', name).replaceAll('{item}', what).replaceAll('{price}', cost)});
    }
    Map<String, int> more(Map<String, int> used) => <String, int>{...used, id: (used[id] ?? 0) + units};
    return ShopTrade._(
      true,
      says,
      ShopViewer(refused: viewer.refused, used: more(viewer.used), all: more(viewer.all), stock: more(viewer.stock), now: viewer.now),
      events,
      entry['closeAfterPurchase'] == true || shop['closeAfterPurchase'] == true,
    );
  }

  static List<(WindowItem, int)> _goods(Object? list) => <(WindowItem, int)>[
    for (final JsonMap goods in asList(list).map(asMap))
      if (shopItem(asMap(goods['item'])) case final WindowItem item) (item.times(1), asInt(goods['amount']) ?? item.count),
  ];

  /// The price of [units] when [price] is for [per], to four places.
  static double _scaled(double price, int units, int per) => units == per ? price : (price * units / per * 10000).roundToDouble() / 10000;

  static String _plain(double price) => '${jsonNumber(price)}';
}

/// What somebody carries who wants to try the offers of [shop]: some of
/// everything that they ask for.
List<WindowItem> shopNeeds(JsonMap shop) {
  final List<WindowItem> found = <WindowItem>[];
  void ask(WindowItem item, int amount) {
    if (found.any((WindowItem other) => SamplePlayer.alike(other, item))) return;
    found.add(item.times(math.max(stackOf(item.id), amount * 3)));
  }

  for (final BoardOffer offer in boardOffers(shop)) {
    final String type = shopEntryType(offer.entry);
    if (type == 'sell') {
      final WindowItem item = shopItem(asMap(offer.entry['item']));
      ask(item, item.count);
    } else if (type == 'trade') {
      for (final (WindowItem need, int amount) in ShopTrade._goods(offer.entry['needs'])) {
        ask(need, amount);
      }
    }
  }
  return found.take(18).toList();
}
