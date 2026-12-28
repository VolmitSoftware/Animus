/// The offers a native (villager trading screen) shop lists, as core's
/// ShopMerchant builds them: enabled modes in `modes` order, then pages, then
/// slots ascending, without static entries. Money is a gold nugget named with
/// the price.
library;

import 'gui_json.dart';
import 'gui_text.dart';
import 'shop_board.dart';
import 'shop_layout.dart';
import 'shop_texts.dart';
import 'shop_viewer.dart';
import 'window_item.dart';

/// The item that stands for money in a native offer.
const String shopMoneyToken = 'minecraft:gold_nugget';

/// One side of an offer: [count] of [item], with [label] on a money token.
class ShopGoods {
  const ShopGoods(this.item, this.count, {this.label, this.shown});

  ShopGoods.of(WindowItem this.shown, {this.label}) : item = shown.id, count = shown.count;

  final String item;
  final int count;
  final String? label;

  /// The item with its words, as the trading screen has it.
  final WindowItem? shown;
}

/// A merchant offer: [costA] and the optional [costB] buy [result].
class ShopOffer {
  const ShopOffer({required this.entryId, required this.costA, required this.result, this.costB, this.key = '', this.uses = (uses: 0, most: null)});

  final String entryId;

  /// Where the entry lives, `page:mode:slot`.
  final String key;
  final ShopGoods costA;
  final ShopGoods? costB;
  final ShopGoods result;

  /// The offer is crossed out when they are spent.
  final ShopUses uses;
}

/// The native style's offers for [shop]. A trade that needs or gives nothing
/// yet is left out.
List<ShopOffer> nativeShopOffers(JsonMap shop, {ShopViewer viewer = const ShopViewer()}) => <ShopOffer>[
  for (final BoardOffer offer in layoutOffers(shop, viewer: viewer))
    if (shopEntryType(offer.entry) != 'trade' ||
        asList(offer.entry['needs']).isNotEmpty && (offer.entry['book'] is String || asList(offer.entry['gives']).isNotEmpty))
      _offer(offer, viewer),
];

ShopOffer _offer(BoardOffer offer, ShopViewer viewer) {
  final JsonMap entry = offer.entry, item = asMap(entry['item']);
  final double price = shopEntryPrice(entry, viewer);
  final String? name = shopEntryName(entry);
  final List<String> lore = shopEntryLore(entry, viewer);
  final JsonList needs = asList(entry['needs']);
  ShopGoods goods(Object? one, {String? name, List<String> lore = const <String>[]}) {
    final JsonMap map = asMap(one);
    return ShopGoods.of(shopItem(asMap(map['item']), count: asInt(map['amount']), name: name, lore: lore));
  }

  final (ShopGoods costA, ShopGoods? costB, ShopGoods result) = switch (shopEntryType(entry)) {
    'trade' => (
      goods(needs.first),
      needs.length > 1 ? goods(needs[1]) : null,
      entry['book'] is String ? ShopGoods.of(shopItem(item, name: name, lore: lore)) : goods(asList(entry['gives']).first, name: name, lore: lore),
    ),
    'sell' => (ShopGoods.of(shopItem(item, name: name)), null, _token(shopText('tokenPays', <String, String>{'price': shopPrice(price)}), lore)),
    _ => (
      _token(price > 0 ? shopText('tokenPrice', <String, String>{'price': shopPrice(price)}) : shopText('tokenFree')),
      null,
      ShopGoods.of(shopItem(item, name: name, lore: lore)),
    ),
  };
  return ShopOffer(entryId: offer.id, key: offer.ref.key, costA: costA, costB: costB, result: result, uses: shopUses(entry, viewer));
}

ShopGoods _token(String name, [List<String> lore = const <String>[]]) => ShopGoods.of(
  shopItem(const <String, Object?>{'id': shopMoneyToken}, name: name, lore: lore),
  label: guiPlainText(name),
);

/// The title of the trading screen. A [villager] adds its level, and names a
/// shop without a title by its profession.
String shopTradeTitle(JsonMap shop, {({String profession, int level})? villager}) {
  final String title = shopTitle(shop);
  if (villager == null) return title;
  return shopText('merchantTitle', <String, String>{
    'title': title == asString(shop['id']) && !villager.profession.endsWith(':none') ? shopItemName(villager.profession) : title,
    'level': shopText('level${villager.level}'),
  });
}
