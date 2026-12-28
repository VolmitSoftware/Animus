/// A shop entry as one player sees it: its item with the price, limit and stock
/// lines, and how often he may still take it.
library;

import 'dart:math' as math;

import '../minecraft_ids.dart';
import 'gui_json.dart';
import 'gui_layout.dart';
import 'gui_text.dart';
import 'shop_texts.dart';
import 'window_item.dart';

/// The player a shop is drawn for.
final class ShopViewer {
  const ShopViewer({
    this.refused = const <String>{},
    this.used = const <String, int>{},
    this.all = const <String, int>{},
    this.stock = const <String, int>{},
    this.now,
  });

  /// One for whom every limited entry of [shop] is used up, or who has none of
  /// the permissions its pages and entries ask for.
  factory ShopViewer.without(JsonMap shop, {bool goods = false, bool permissions = false}) {
    final Iterable<JsonMap> entries = <JsonMap>[
      for (final Object? page in asList(shop['pages']))
        for (final Object? grid in asMap(page).values)
          for (final Object? entry in asMap(grid).values) asMap(entry),
    ];
    Map<String, int> most(int? Function(JsonMap entry) of) => <String, int>{
      if (goods)
        for (final JsonMap entry in entries)
          if (of(entry) case final int most) '${entry['id']}': most,
    };
    return ShopViewer(
      refused: <String>{
        if (permissions) ...<String>[
          for (final Object? page in asList(shop['pages'])) ?asString(asMap(page)['permission']),
          for (final JsonMap entry in entries) ?asString(entry['permission']),
        ],
      },
      used: most((JsonMap entry) => asInt(asMap(entry['limit'])['perPlayer'])),
      all: most((JsonMap entry) => asInt(asMap(entry['limit'])['global'])),
      stock: most((JsonMap entry) => asInt(asMap(entry['stock'])['maximum'])),
    );
  }

  /// Permissions he lacks.
  final Set<String> refused;

  /// What he, all players and the stock have used, by the id of the entry.
  final Map<String, int> used, all, stock;

  /// The time a discount is read at; that of the computer when left out.
  final DateTime? now;

  bool may(Object? permission) => permission is! String || !refused.contains(permission);
}

/// A word of a shop file: `Buy` names buy as well.
String? shopWord(Object? value) => asString(value)?.replaceAllMapped(RegExp('[A-Z]'), (Match letter) => letter[0]!.toLowerCase());

String shopEntryType(JsonMap entry) => shopWord(entry['type']) ?? 'static';

double _money(Object? value) => switch (value) {
  final num number => number.toDouble(),
  final String text => double.tryParse(text) ?? 0,
  _ => 0,
};

/// The price of [entry] at the viewer's time, with its discount.
double shopEntryPrice(JsonMap entry, ShopViewer viewer) {
  if (entry['discount'] is! Map<String, Object?>) return _money(entry['price']);
  final JsonMap discount = asMap(entry['discount']);
  final DateTime now = viewer.now ?? DateTime.now();
  final DateTime? start = DateTime.tryParse(asString(discount['start']) ?? ''), end = DateTime.tryParse(asString(discount['end']) ?? '');
  final bool active = (start == null || !now.isBefore(start)) && (end == null || now.isBefore(end));
  return _money(active ? discount['price'] : entry['price']);
}

int _amount(JsonMap goods) => asInt(goods['amount']) ?? asInt(asMap(goods['item'])['count']) ?? 1;

/// The lines under the name of [entry], with their colour codes.
List<String> shopEntryLore(JsonMap entry, ShopViewer viewer) {
  final JsonMap display = asMap(entry['display']), limit = asMap(entry['limit']), stock = asMap(entry['stock']);
  final double price = shopEntryPrice(entry, viewer);
  final int levels = asInt(entry['levels']) ?? 0;
  final int? perPlayer = asInt(limit['perPlayer']), reset = asInt(limit['resetSeconds']), maximum = asInt(stock['maximum']);
  final bool limits = display['showLimit'] != false;
  final String id = '${entry['id']}';
  String goods(Object? one) =>
      shopText('goodsLine', <String, String>{'item': '${_amount(asMap(one))}x ${shopItemName(asString(asMap(asMap(one)['item'])['id']) ?? '')}'});
  final String priceLine = shopText('priceLine', <String, String>{'price': shopPrice(price)}),
      levelsLine = shopText('levelsLine', <String, String>{'levels': '$levels'});
  return <String>[
    ...jsonStrings(display['lore']),
    if (display['showPrice'] != false)
      ...switch (shopEntryType(entry)) {
        'buy' || 'command' => <String>[
          if (price > 0) priceLine,
          if (levels > 0) levelsLine,
          if (price == 0 && levels == 0) shopText('freeLine'),
          if (entry['allowStack'] == true) shopText('stackLine'),
        ],
        'sell' => <String>[
          shopText('payLine', <String, String>{'price': shopPrice(price)}),
          if (entry['allowStack'] == true) shopText('stackLine'),
        ],
        'trade' => <String>[
          shopText('needsLine'),
          for (final Object? need in asList(entry['needs'])) goods(need),
          shopText('givesLine'),
          if (entry['book'] case final String title)
            shopText('goodsLine', <String, String>{
              'item': shopText('bookCopy', <String, String>{'title': title}),
            })
          else
            for (final Object? give in asList(entry['gives'])) goods(give),
          if (price > 0) priceLine,
          if (levels > 0) levelsLine,
        ],
        _ => const <String>[],
      },
    if (limits && perPlayer != null) ...<String>[
      shopText('limitLine', <String, String>{'used': '${viewer.used[id] ?? 0}', 'limit': '$perPlayer'}),
      if (reset != null) shopText('resetLine', <String, String>{'period': shopPeriod(reset)}),
    ],
    if (limits && maximum != null) shopText('stockLine', <String, String>{'left': '${math.max(0, maximum - (viewer.stock[id] ?? 0))}'}),
    if (!viewer.may(entry['permission'])) shopText('lockedLine'),
  ];
}

/// The name of [entry], with its colour codes. Without one the item keeps its own.
String? shopEntryName(JsonMap entry) => asString(asMap(entry['display'])['name']) ?? (entry['book'] is String ? '&f${entry['book']}' : null);

/// [item] of a shop file, named and explained.
WindowItem shopItem(JsonMap item, {int? count, String? name, List<String> lore = const <String>[]}) => WindowItem(
  normalizeMinecraftId(asString(item['id']) ?? 'minecraft:barrier'),
  count: (count ?? asInt(item['count']) ?? 1).clamp(1, 99),
  components: asString(item['components']),
  name: name == null ? null : guiColorize(name),
  lore: <String>[for (final String line in lore) guiColorize(line)],
);

/// [entry] in [slot] of a window.
ChestCell shopEntryCell(JsonMap entry, ShopViewer viewer, {required int slot, required List<JsonStep> definition, String? maskChar}) {
  final WindowItem item = shopItem(asMap(entry['item']), name: shopEntryName(entry), lore: shopEntryLore(entry, viewer));
  return ChestCell(
    slot: slot,
    source: ChestCellSource.entry,
    icon: <String, Object?>{'type': 'item', 'item': item.id, 'count': item.count, 'name': ?shopEntryName(entry), 'lore': shopEntryLore(entry, viewer)},
    item: item,
    definition: definition,
    maskChar: maskChar,
  );
}

/// How often an entry was taken and how often it may be, null for no end.
typedef ShopUses = ({int uses, int? most});

extension ShopUsesSpent on ShopUses {
  bool get spent => most != null && uses >= most!;
}

/// The uses of the limit or stock with the least left; a locked entry counts
/// as used up.
ShopUses shopUses(JsonMap entry, ShopViewer viewer) {
  final String id = '${entry['id']}';
  int? most, left;
  void cap(Object? maximum, Map<String, int> used) {
    final int? limit = asInt(maximum);
    if (limit == null) return;
    final int remaining = limit - (used[id] ?? 0);
    if (left != null && remaining >= left!) return;
    left = remaining;
    most = limit;
  }

  final JsonMap limit = asMap(entry['limit']);
  cap(limit['perPlayer'], viewer.used);
  cap(limit['global'], viewer.all);
  cap(asMap(entry['stock'])['maximum'], viewer.stock);
  if (!viewer.may(entry['permission'])) return (uses: most ?? 1, most: most ?? 1);
  return most == null ? (uses: 0, most: null) : (uses: most! - math.max(0, left!), most: most);
}
