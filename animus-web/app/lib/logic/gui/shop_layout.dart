/// A shop as chest windows, as core's ShopScreen draws them: its own pages with
/// the controls in the bottom row, the window that asks before a purchase, the
/// one of a shop without entries, and the chest GUI its `layout` names, whose
/// list area holds every offer in trading screen order.
library;

import 'gui_json.dart';
import 'gui_layout.dart';
import 'gui_text.dart';
import 'gui_values.dart';
import 'shop_board.dart';
import 'shop_texts.dart';
import 'shop_viewer.dart';

/// Whether [gui] has a list area a shop can fill.
bool layoutHasList(JsonMap gui) => asString(asMap(gui['list'])['area']) != null;

/// A shop's name in a title: its title, or its id.
String shopTitle(JsonMap shop) => asString(shop['title']) ?? asString(shop['id']) ?? '';

/// The pages [viewer] may see, by their place in the file.
List<int> shopVisiblePages(JsonMap shop, ShopViewer viewer) => <int>[
  for (final (int index, Object? page) in asList(shop['pages']).indexed)
    if (viewer.may(asMap(page)['permission'])) index,
];

/// The modes that hold an entry on a page [viewer] may see, in switch order.
List<String> shopFilledModes(JsonMap shop, ShopViewer viewer) {
  final JsonList pages = asList(shop['pages']);
  final List<int> visible = shopVisiblePages(shop, viewer);
  return <String>[
    for (final String mode in enabledShopModes(shop))
      if (visible.any((int page) => asMap(asMap(pages[page])[mode]).isNotEmpty)) mode,
  ];
}

/// Every offer [viewer] is shown, without the static entries.
List<BoardOffer> layoutOffers(JsonMap shop, {ShopViewer viewer = const ShopViewer()}) {
  final Set<int> visible = shopVisiblePages(shop, viewer).toSet();
  return <BoardOffer>[
    for (final BoardOffer offer in boardOffers(shop))
      if (offer.modeOn && shopEntryType(offer.entry) != 'static' && visible.contains(offer.ref.page)) offer,
  ];
}

ChestCell _button(int slot, String item, String name, [List<String> lore = const <String>[]]) => ChestCell(
  slot: slot,
  source: ChestCellSource.control,
  icon: <String, Object?>{'type': 'item', 'item': item, 'name': name, if (lore.isNotEmpty) 'lore': lore},
  item: shopItem(<String, Object?>{'id': item}, name: name, lore: lore),
);

ChestLayout _window(String title, int rows, Map<int, ChestCell> cells) => ChestLayout(
  width: 9,
  rows: rows,
  title: title,
  shownTitle: guiColorize(title),
  cells: <ChestCell>[for (int slot = 0; slot < rows * 9; slot++) cells[slot] ?? ChestCell(slot: slot, source: ChestCellSource.empty)],
);

/// What each button of the bottom row does: `previous`, `close`, `next`, `mode`.
/// [at] is the page's place among [pages] that are shown.
Map<int, String> shopControls(int rows, {required int at, required int pages, required int modes}) {
  final int bottom = (rows - 1) * 9;
  return <int, String>{if (at > 0) bottom + 2: 'previous', bottom + 4: 'close', if (at < pages - 1) bottom + 6: 'next', if (modes > 1) bottom + 8: 'mode'};
}

const Map<String, (String, String)> _modeLooks = <String, (String, String)>{
  'buy': ('minecraft:emerald', 'modeBuy'),
  'sell': ('minecraft:gold_ingot', 'modeSell'),
  'trade': ('minecraft:chest', 'modeTrade'),
};

/// The entries of one shop page and mode, with the controls a player sees. A
/// control covers the entry under it.
ChestLayout layoutShop(JsonMap shop, {required int page, required String mode, ShopViewer viewer = const ShopViewer()}) {
  final JsonList pages = asList(shop['pages']);
  final int rows = shopPageRows(shop, page);
  final List<int> visible = shopVisiblePages(shop, viewer);
  final int at = visible.indexOf(page);
  final (String modeItem, String modeWord) = _modeLooks[mode] ?? _modeLooks['buy']!;
  final JsonMap grid = asMap(asMap(pages.elementAtOrNull(page))[mode]);
  return _window('${shopTitle(shop)}${visible.length > 1 ? ' &8(${at + 1}/${visible.length})' : ''}', rows, <int, ChestCell>{
    for (int slot = 0; slot < rows * 9; slot++)
      if (grid['$slot'] case final JsonMap entry) slot: shopEntryCell(entry, viewer, slot: slot, definition: <JsonStep>['pages', page, mode, '$slot']),
    for (final MapEntry<int, String> control in shopControls(rows, at: at, pages: visible.length, modes: shopFilledModes(shop, viewer).length).entries)
      control.key: switch (control.value) {
        'close' => _button(control.key, 'minecraft:barrier', shopText('close')),
        'mode' => _button(control.key, modeItem, shopText('mode', <String, String>{'mode': shopText(modeWord)}), <String>[shopText('modeHint')]),
        final String turn => _button(control.key, 'minecraft:arrow', shopText(turn)),
      },
  });
}

const int _middle = 13;
const int shopConfirmSlot = 11, shopCancelSlot = 15, shopEmptyCloseSlot = 22;

/// The window of a shop that holds no entries at all.
ChestLayout layoutEmptyShop(JsonMap shop) => _window(shopTitle(shop), 3, <int, ChestCell>{
  _middle: _button(_middle, 'minecraft:paper', shopText('empty'), <String>[shopText('emptyHint')]),
  shopEmptyCloseSlot: _button(shopEmptyCloseSlot, 'minecraft:barrier', shopText('close')),
});

/// The window that asks before [offer] is bought.
ChestLayout layoutShopConfirm(BoardOffer offer, ShopViewer viewer) => _window(shopText('confirmTitle'), 3, <int, ChestCell>{
  shopConfirmSlot: _button(shopConfirmSlot, 'minecraft:lime_wool', shopText('confirm')),
  _middle: shopEntryCell(offer.entry, viewer, slot: _middle, definition: offer.ref.steps),
  shopCancelSlot: _button(shopCancelSlot, 'minecraft:red_wool', shopText('cancel')),
});

/// [shop] in [gui] on list page [page] (from 0), with the page count. [values]
/// are the viewer's, those of the sample by default.
({ChestLayout layout, int pages}) layoutShopInGui(
  JsonMap gui,
  JsonMap shop, {
  int page = 0,
  int? variant,
  ShopViewer viewer = const ShopViewer(),
  GuiValues? values,
}) {
  final List<BoardOffer> offers = layoutOffers(shop, viewer: viewer);
  final GuiValues read = (values ?? GuiValues.sample()).withLocal('args.shop', asString(shop['id']) ?? '').withLocal('args.title', shopTitle(shop));
  final String? area = asString(asMap(gui['list'])['area']);
  final ChestLayout drawn = layoutChest(
    gui,
    variant: variant,
    values: read,
    page: page,
    fill: (
      count: offers.length,
      cell: (int index, int slot) => shopEntryCell(offers[index].entry, viewer, slot: slot, definition: offers[index].ref.steps, maskChar: area),
    ),
  );
  return (layout: drawn, pages: drawn.pages);
}

/// The offer a cell shows, or null for any other cell.
OfferRef? offerAtCell(ChestCell cell) {
  final List<JsonStep>? steps = cell.definition;
  if (cell.source != ChestCellSource.entry || steps == null || steps.length != 4 || steps[0] != 'pages') return null;
  final Object page = steps[1];
  final int? slot = int.tryParse('${steps[3]}');
  if (page is! int || slot == null) return null;
  return OfferRef(page, steps[2] as String, slot);
}

/// [layout] as a player sees it for whom every limited offer is used up
/// ([soldOut]) or who lacks the offers' permissions ([noPermission]): those
/// offers dimmed, their lines as the server writes them.
ChestLayout shopShownAs(ChestLayout layout, JsonMap shop, {required bool soldOut, required bool noPermission}) {
  if (!soldOut && !noPermission) return layout;
  final ShopViewer viewer = ShopViewer.without(shop, goods: soldOut, permissions: noPermission);
  final JsonList pages = asList(shop['pages']);
  ChestCell shown(ChestCell cell) {
    final OfferRef? ref = offerAtCell(cell);
    if (ref == null) return cell;
    final JsonMap entry = asMap(asMap(asMap(pages.elementAtOrNull(ref.page))[ref.grid])['${ref.slot}']);
    return shopEntryCell(entry, viewer, slot: cell.slot, definition: ref.steps, maskChar: cell.maskChar).copyWith(hidden: shopUses(entry, viewer).spent);
  }

  return ChestLayout(
    width: layout.width,
    rows: layout.rows,
    title: layout.title,
    shownTitle: layout.shownTitle,
    cells: <ChestCell>[for (final ChestCell cell in layout.cells) shown(cell)],
    page: layout.page,
    pages: layout.pages,
  );
}
